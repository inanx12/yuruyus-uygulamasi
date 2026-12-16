import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patika/models/walk.dart';
import 'package:patika/services/reminders.dart';
import 'package:patika/services/storage.dart';
import 'package:patika/services/streak.dart';
import 'package:patika/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemStorage extends Storage {
  List<Walk> saved = [];
  @override
  Future<List<Walk>> loadWalks() async => List.of(saved);
  @override
  Future<void> saveWalks(List<Walk> walks) async => saved = List.of(walks);
}

Walk _walk(DateTime start, double km) => Walk(
  id: '${start.millisecondsSinceEpoch}',
  startedAt: start,
  durationSec: (km * 720).round(),
  distanceM: km * 1000,
  kcal: km * 60,
  activeKcal: km * 45,
  maxSpeedMps: 1.6,
  elevationGainM: 0,
  elevationLossM: 0,
  uphillM: 0,
  flatM: km * 1000,
  downhillM: 0,
  steps: 0,
  points: const [],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('patika/native');
  final calls = <MethodCall>[];
  late Map<String, int> history;
  late int today;

  final now = DateTime.now();
  final todayDate = DateTime(now.year, now.month, now.day);
  DateTime daysAgo(int n) =>
      DateTime(todayDate.year, todayDate.month, todayDate.day - n, 9);

  setUp(() {
    calls.clear();
    history = {};
    today = 0;
    SharedPreferences.setMockInitialValues({
      'flutter.profile': jsonEncode({
        'name': 'Test',
        'sex': 'male',
        'age': 21,
        'heightCm': 178,
        'weightKg': 75,
        'dailyGoalKm': 5,
      }),
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'hcStatus' => 'available',
            'hcPermissions' ||
            'hcRequestPermissions' => {'write': true, 'steps': true},
            'hcWriteWalk' => true,
            'hcTodaySteps' => today,
            'hcStepsByDay' => history,
            _ => null,
          };
        });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('ilk açılışta seri geçmiş yürüyüşlerden kurulur', () async {
    final s = AppState(
      _MemStorage()
        ..saved = [
          _walk(daysAgo(2), 5.5),
          _walk(daysAgo(1), 6),
          _walk(daysAgo(3), 1),
        ],
    );
    await s.load();
    expect(s.streak, 2); // 3 gün önce kısa yürüyüş → seri oradan başlar
    expect(s.ledger.markOf(daysAgo(3)), DayMark.missed);
  });

  test(
    'adımla tamamlanan gün, Health Connect okunmadan kaçırıldı sayılmaz',
    () async {
      SharedPreferences.setMockInitialValues({
        ...await _prefsWith({'flutter.healthSync': true}),
        'flutter.streakLedger': jsonEncode(
          StreakLedger(settledThrough: daysAgo(3)).toJson(),
        ),
      });
      history = {
        StreakLedger.key(daysAgo(2)): 9000,
        StreakLedger.key(daysAgo(1)): 8500,
      };
      final s = AppState(_MemStorage());
      await s.load();
      // Henüz Health Connect okunmadı: günler kapatılmamalı.
      expect(s.ledger.markOf(daysAgo(2)), isNull);
      await s.refreshHealth();
      expect(s.ledger.markOf(daysAgo(2)), DayMark.done);
      expect(s.ledger.markOf(daysAgo(1)), DayMark.done);
      expect(s.streak, 2);
    },
  );

  test('yürüyüş hedefi geçince kutlama bekler ve hatırlatıcı susar', () async {
    final s = AppState(_MemStorage());
    await s.load();
    await s.refreshHealth();
    expect(s.todayDone, isFalse);
    await s.addWalk(_walk(DateTime.now(), 5.2));
    expect(s.todayDone, isTrue);
    final e = s.takeCelebration();
    expect(e?.streak, 1);
    expect(s.takeCelebration(), isNull); // bir kez
    final sync = calls.lastWhere((c) => c.method == 'syncReminders');
    expect(sync.arguments['doneDate'], StreakLedger.key(DateTime.now()));
    expect(calls.any((c) => c.method == 'cancelReminder'), isTrue);
  });

  test('hatırlatma varsayılan kapalı; açılınca saatle iletilir', () async {
    final s = AppState(_MemStorage());
    await s.load();
    expect(s.remindersOn, isFalse);
    await s.updateReminder(0, const ReminderSlot(hour: 21, minute: 30));
    await s.setRemindersOn(true);
    final sync = calls.lastWhere((c) => c.method == 'syncReminders');
    expect(sync.arguments['enabled'], isTrue);
    expect(sync.arguments['slots'], [
      {'h': 21, 'm': 30, 'd': 0x7F},
    ]);
  });

  test('seri kapatılınca hesaplama sürer, sadece gizlenir', () async {
    final s = AppState(_MemStorage());
    await s.load();
    await s.setStreakEnabled(false);
    await s.addWalk(_walk(DateTime.now(), 6));
    expect(s.todayDone, isTrue); // ilerleme kaydedildi
    expect(s.takeCelebration(), isNull); // ama kutlama yok
    await s.setStreakEnabled(true);
    expect(s.streak, 1);
  });

  test('kalan metni: mesafe ve adım birlikte', () async {
    today = 6240;
    final s = AppState(_MemStorage());
    await s.load();
    await s.connectHealth();
    expect(s.remainingText, '5,0 km ya da 1.760 adım');
  });
}

Future<Map<String, Object>> _prefsWith(Map<String, Object> extra) async => {
  'flutter.profile': jsonEncode({
    'name': 'Test',
    'sex': 'male',
    'age': 21,
    'heightCm': 178,
    'weightKg': 75,
    'dailyGoalKm': 5,
  }),
  ...extra,
};
