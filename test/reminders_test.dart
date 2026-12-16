import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patika/models/walk.dart';
import 'package:patika/services/backup.dart';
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

Walk _walk(String id, DateTime start, double km, {int? sec}) => Walk(
  id: id,
  startedAt: start,
  durationSec: sec ?? (km * 720).round(), // 5 km/sa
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

final _profileJson = jsonEncode({
  'name': 'İnan Esen',
  'sex': 'male',
  'age': 21,
  'heightCm': 178,
  'weightKg': 75,
  'dailyGoalKm': 5,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  DateTime daysAgo(int n, [int hour = 9]) =>
      DateTime(today.year, today.month, today.day - n, hour);

  group('ReminderSlot', () {
    test('gün metni', () {
      expect(const ReminderSlot(hour: 8, minute: 5).daysText, 'Her gün');
      expect(const ReminderSlot(hour: 8, minute: 5).time, '08:05');
      expect(
        const ReminderSlot(
          hour: 8,
          minute: 0,
          days: ReminderSlot.weekdays,
        ).daysText,
        'Hafta içi',
      );
      expect(
        const ReminderSlot(
          hour: 8,
          minute: 0,
          days: ReminderSlot.weekend,
        ).daysText,
        'Hafta sonu',
      );
      expect(
        const ReminderSlot(hour: 8, minute: 0, days: 0x15).daysText,
        'Pt, Ça, Cu',
      );
      expect(
        const ReminderSlot(hour: 8, minute: 0, days: 0).daysText,
        'Hiçbir gün',
      );
    });

    test('gün aç/kapa ve Kotlin ile aynı bit düzeni', () {
      const s = ReminderSlot(hour: 19, minute: 0);
      final noSunday = s.toggleDay(DateTime.sunday);
      expect(noSunday.activeOn(DateTime.sunday), isFalse);
      expect(noSunday.activeOn(DateTime.monday), isTrue);
      expect(noSunday.days, 0x3F);
      expect(noSunday.toggleDay(DateTime.sunday), s);
    });

    test('JSON: bozuk girdiler atlanır, değerler sınırlanır', () {
      final list = ReminderSlot.listFromJson([
        {'h': 19, 'm': 30, 'd': 3},
        {'h': 99, 'm': -4},
        {'x': 1},
        'metin',
      ]);
      expect(list, [
        const ReminderSlot(hour: 19, minute: 30, days: 3),
        const ReminderSlot(hour: 23, minute: 0),
      ]);
      expect(ReminderSlot.listFromJson(null), isEmpty);
    });
  });

  group('WalkHabits', () {
    test('son yürüyüş, haftalık km ve kişisel hız', () {
      final h = WalkHabits.from([
        _walk('a', daysAgo(10), 5),
        _walk('b', daysAgo(2), 4, sec: 3000), // 4.8 km/sa
        _walk('c', daysAgo(1), 6, sec: 4320), // 5 km/sa
        _walk('kisa', daysAgo(0, 8), 0.2, sec: 60), // hıza katılmaz
      ], now);
      expect(h.lastWalkDate, daysAgo(0, 8));
      expect(h.weekKm, closeTo(10.2, 1e-9)); // 10 gün önceki dahil değil
      // (4+6+5) km / (3000+4320+3600) sn
      expect(h.avgKmh, closeTo(15 / (10920 / 3600), 1e-9));
    });

    test('yürüyüş yoksa varsayılanlar', () {
      final h = WalkHabits.from(const [], now);
      expect(h.lastWalkDate, isNull);
      expect(h.avgKmh, WalkHabits.defaultKmh);
    });

    test('hız 3-7 km/sa ile sınırlanır (GPS hatası)', () {
      final h = WalkHabits.from([_walk('x', daysAgo(1), 10, sec: 600)], now);
      expect(h.avgKmh, 7.0);
    });
  });

  group('AppState hatırlatmalar', () {
    const channel = MethodChannel('patika/native');
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return switch (call.method) {
              'hcStatus' => 'available',
              'hcPermissions' => {'write': false, 'steps': false},
              _ => null,
            };
          });
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    Map<dynamic, dynamic> lastSync() =>
        calls.lastWhere((c) => c.method == 'syncReminders').arguments as Map;

    test('v1.0.8 akşam hatırlatması yeni yapıya taşınır', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.profile': _profileJson,
        'flutter.streakReminder': true,
        'flutter.reminderHour': 21,
        'flutter.reminderMinute': 45,
      });
      final s = AppState(_MemStorage());
      await s.load();
      expect(s.remindersOn, isTrue);
      expect(s.reminders, [const ReminderSlot(hour: 21, minute: 45)]);
      expect(lastSync()['enabled'], isTrue);
    });

    test('ilk kurulumda kapalı, tek saat 19:00', () async {
      SharedPreferences.setMockInitialValues({'flutter.profile': _profileJson});
      final s = AppState(_MemStorage());
      await s.load();
      expect(s.remindersOn, isFalse);
      expect(s.reminders.single.time, '19:00');
      expect(lastSync()['enabled'], isFalse);
    });

    test('ekle / değiştir / sil, en fazla 3 saat; kalıcı', () async {
      SharedPreferences.setMockInitialValues({'flutter.profile': _profileJson});
      final storage = _MemStorage();
      final s = AppState(storage);
      await s.load();
      await s.setRemindersOn(true);
      await s.addReminder();
      await s.addReminder();
      await s.addReminder(); // 4. eklenmez
      expect(s.reminders.map((r) => r.hour), [19, 12, 8]);
      await s.updateReminder(
        1,
        const ReminderSlot(hour: 12, minute: 30, days: ReminderSlot.weekdays),
      );
      await s.removeReminder(2);
      expect(lastSync()['slots'], [
        {'h': 19, 'm': 0, 'd': 0x7F},
        {'h': 12, 'm': 30, 'd': 0x1F},
      ]);

      final again = AppState(storage);
      await again.load();
      expect(again.remindersOn, isTrue);
      expect(again.reminders.length, 2);
      expect(again.reminders[1].daysText, 'Hafta içi');

      // Son saat silinince hatırlatmalar kapanır.
      await again.removeReminder(0);
      await again.removeReminder(0);
      expect(again.remindersOn, isFalse);
      expect(lastSync()['enabled'], isFalse);
    });

    test('Android\'e giden durum bilgisi', () async {
      SharedPreferences.setMockInitialValues({'flutter.profile': _profileJson});
      final s = AppState(
        _MemStorage()
          ..saved = [
            _walk('dun', daysAgo(1), 6),
            _walk('bugun', daysAgo(0, 7), 1.5),
          ],
      );
      await s.load();
      final m = lastSync();
      expect(m['name'], 'İnan'); // yalnızca ilk ad
      expect(m['streak'], 1);
      expect(m['doneDate'], isNull); // bugün 1,5/5 km
      expect(m['dataDate'], StreakLedger.key(now));
      expect(m['goalKm'], 5.0);
      expect(m['todayKm'], closeTo(1.5, 1e-9));
      expect(m['usesKm'], isTrue);
      expect(m['lastWalkDate'], StreakLedger.key(now));
      expect(m['weekKm'], closeTo(7.5, 1e-9));
      expect(m['avgKmh'], closeTo(5.0, 1e-9));
      expect(m['todaySteps'], -1); // Health Connect yok

      // Hedef tamamlanınca gösterilmiş bildirim kalkar, bugün susar.
      await s.addWalk(_walk('aksam', DateTime.now(), 4));
      expect(lastSync()['doneDate'], StreakLedger.key(now));
      expect(calls.any((c) => c.method == 'cancelReminder'), isTrue);
    });

    test('yedekte saatler taşınır; açık olması izin ister', () async {
      SharedPreferences.setMockInitialValues({'flutter.profile': _profileJson});
      final s = AppState(_MemStorage());
      await s.load();
      await s.setRemindersOn(true);
      await s.updateReminder(0, const ReminderSlot(hour: 7, minute: 15));
      final bytes = s.snapshot().encode();

      SharedPreferences.setMockInitialValues({});
      final fresh = AppState(_MemStorage());
      await fresh.load();
      final r = await fresh.restoreBackup(
        BackupData.decode(bytes),
        replace: true,
      );
      expect(fresh.reminders, [const ReminderSlot(hour: 7, minute: 15)]);
      expect(fresh.remindersOn, isFalse);
      expect(r.reEnable, ['hatırlatmalar']);
    });
  });
}
