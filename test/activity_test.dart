import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patika/models/user_profile.dart';
import 'package:patika/models/walk.dart';
import 'package:patika/services/activity.dart';
import 'package:patika/services/storage.dart';
import 'package:patika/state/app_state.dart';
import 'package:patika/widgets/activity_chart.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemStorage extends Storage {
  List<Walk> saved = [];
  @override
  Future<List<Walk>> loadWalks() async => List.of(saved);
  @override
  Future<void> saveWalks(List<Walk> walks) async => saved = List.of(walks);
}

const _p = UserProfile(
  name: 'Test',
  sex: Sex.male,
  age: 21,
  heightCm: 178,
  weightKg: 75,
  dailyGoalKm: 5,
);

Walk _walk(String id, DateTime start, int minutes, double activeKcal) => Walk(
  id: id,
  startedAt: start,
  durationSec: minutes * 60,
  distanceM: minutes * 80.0,
  kcal: activeKcal + 20,
  activeKcal: activeKcal,
  maxSpeedMps: 1.6,
  elevationGainM: 0,
  elevationLossM: 0,
  uphillM: 0,
  flatM: minutes * 80.0,
  downhillM: 0,
  steps: 0,
  points: const [],
);

void main() {
  final day = DateTime(2026, 12, 18);
  DateTime at(int h, [int m = 0]) => DateTime(2026, 12, 18, h, m);

  group('DayActivity', () {
    test('adımlar 10 dakikalık dilimlere ve saatlere oturur', () {
      final a = DayActivity.build(
        day: day,
        buckets: {
          at(9, 0): 300,
          at(9, 10): 500,
          at(9, 50): 200,
          at(14, 20): 40,
        },
        walks: const [],
        profile: _p,
      );
      expect(a.steps.length, 144);
      expect(a.totalSteps, 1040);
      expect(a.hourlySteps[9], 1000);
      expect(a.hourlySteps[14], 40);
      expect(a.stepsInHour(9), [300, 500, 0, 0, 0, 200]);
      expect(a.peakHour, 9);
      // 9:00 ≥ 250 adım: hareketli; 14:00 (40 adım) değil.
      expect(a.activeHours, 1);
    });

    test('günün dışındaki dilimler yok sayılır', () {
      final a = DayActivity.build(
        day: day,
        buckets: {
          DateTime(2026, 12, 17, 23, 50): 999,
          DateTime(2026, 12, 19, 0, 0): 999,
          at(23, 50): 7,
        },
        walks: const [],
        profile: _p,
      );
      expect(a.totalSteps, 7);
      expect(a.hourlySteps[23], 7);
    });

    test('adımdan aktif kalori: adım uzunluğu × kilo (ACSM düz yol)', () {
      final a = DayActivity.build(
        day: day,
        buckets: {at(8): 1000},
        walks: const [],
        profile: _p,
      );
      // 1000 adım × 0,7387 m = 738,7 m; net 0,1 ml/kg/m → 0,0005 kcal/kg/m
      final expected = 0.0005 * 1000 * DayActivity.strideM(_p) * 75;
      expect(a.totalKcal, closeTo(expected, 0.01));
      expect(a.totalKcal, closeTo(27.7, 0.1));
      expect(a.distanceKm(_p), closeTo(0.7387, 0.001));
    });

    test('Patika yürüyüşü: kalorisi süreye yayılır, adımla toplanmaz', () {
      // 09:05–09:35 (30 dk) 60 kcal = 2 kcal/dk → tam dilim 20, yarım dilim 10
      final a = DayActivity.build(
        day: day,
        buckets: {at(9, 10): 50}, // az adım: yürüyüşün kalorisi büyük
        walks: [_walk('w', at(9, 5), 30, 60)],
        profile: _p,
      );
      final k = a.kcalInHour(9);
      expect(k[0], closeTo(10, 0.01));
      expect(k[1], closeTo(20, 0.01));
      expect(k[2], closeTo(20, 0.01));
      expect(k[3], closeTo(10, 0.01));
      expect(k[4], 0);
      expect(a.totalKcal, closeTo(60, 0.01));
      expect(a.hourlyWalking[9], isTrue);
      expect(a.hourlyWalking[10], isFalse);
      expect(a.activeHours, 1); // 50 adım ama yürüyüş var
    });

    test('adım kalorisi büyükse o kullanılır (çift sayım yok)', () {
      final a = DayActivity.build(
        day: day,
        buckets: {at(9, 0): 1200},
        walks: [_walk('w', at(9, 0), 10, 5)],
        profile: _p,
      );
      final stepKcal = 0.0005 * 1200 * DayActivity.strideM(_p) * 75;
      expect(a.kcalInHour(9)[0], closeTo(stepKcal, 0.01));
      expect(a.totalKcal, closeTo(stepKcal, 0.01));
    });

    test('gece yarısını aşan yürüyüşün yalnızca bu güne düşen kısmı', () {
      final a = DayActivity.build(
        day: day,
        buckets: const {},
        walks: [_walk('w', DateTime(2026, 12, 17, 23, 50), 20, 20)],
        profile: _p,
      );
      expect(a.totalKcal, closeTo(10, 0.01));
      expect(a.walking.first, isTrue);
      expect(a.walking[1], isFalse);
    });

    test('boş gün', () {
      final a = DayActivity.build(
        day: day,
        buckets: const {},
        walks: const [],
        profile: _p,
      );
      expect(a.isEmpty, isTrue);
      expect(a.peakHour, isNull);
      expect(a.activeHours, 0);
    });
  });

  test('eksen için yuvarlak üst sınır', () {
    expect(niceCeil(0), 1);
    expect(niceCeil(7), 10);
    expect(niceCeil(13), 20);
    expect(niceCeil(1240), 2000);
    expect(niceCeil(2400), 2500);
    expect(niceCeil(4100), 5000);
    expect(formatCount(1240), '1.240');
  });

  group('AppState aktivite', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('patika/native');
    final calls = <MethodCall>[];
    var stepsPermission = true;

    setUp(() {
      calls.clear();
      stepsPermission = true;
      SharedPreferences.setMockInitialValues({
        'flutter.profile': jsonEncode(_p.toJson()),
        'flutter.healthSync': true,
      });
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return switch (call.method) {
              'hcStatus' => 'available',
              'hcPermissions' => {'write': false, 'steps': stepsPermission},
              'hcTodaySteps' => 1500,
              'hcStepsByDay' => <String, int>{},
              'hcStepsBuckets' => {
                // Gün başından 9 saat sonra 1500 adım.
                (call.arguments['from'] as int) + 9 * 3600000: 1500,
              },
              _ => null,
            };
          });
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    int bucketCalls() =>
        calls.where((c) => c.method == 'hcStepsBuckets').length;

    test('bugün ana sayfa için açılışta okunur', () async {
      final s = AppState(_MemStorage());
      await s.load();
      await s.refreshHealth();
      expect(bucketCalls(), 1);
      final a = s.todayActivity!;
      expect(a.hasSteps, isTrue);
      expect(a.hourlySteps[9], 1500);
      final args = calls
          .firstWhere((c) => c.method == 'hcStepsBuckets')
          .arguments;
      expect(args['minutes'], 10);
      expect(
        (args['to'] as int) - (args['from'] as int),
        inInclusiveRange(23 * 3600000, 25 * 3600000),
      );
    });

    test('geçmiş gün bir kez okunur, sonra önbellekten', () async {
      final s = AppState(_MemStorage());
      await s.load();
      await s.refreshHealth();
      calls.clear();
      final y = DateTime.now().subtract(const Duration(days: 1));
      final a = await s.activityFor(y);
      expect(a!.hourlySteps[9], 1500);
      await s.activityFor(y);
      expect(bucketCalls(), 1);
      // Bugün her seferinde tazelenir.
      await s.activityFor(DateTime.now());
      await s.activityFor(DateTime.now());
      expect(bucketCalls(), 3);
    });

    test('adım izni yoksa okunmaz, yürüyüşler yine görünür', () async {
      stepsPermission = false;
      final now = DateTime.now();
      final s = AppState(
        _MemStorage()
          ..saved = [
            _walk('w', DateTime(now.year, now.month, now.day, 7), 20, 40),
          ],
      );
      await s.load();
      await s.refreshHealth();
      final a = await s.activityFor(now);
      expect(bucketCalls(), 0);
      expect(a!.hasSteps, isFalse);
      expect(a.totalSteps, 0);
      expect(a.totalKcal, closeTo(40, 0.01));
      expect(a.hourlyWalking[7], isTrue);
    });
  });
}
