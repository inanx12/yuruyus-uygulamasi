import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:patika/models/user_profile.dart';
import 'package:patika/models/walk.dart';
import 'package:patika/services/backup.dart';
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

Walk _walk(String id, DateTime start, double km) => Walk(
  id: id,
  startedAt: start,
  durationSec: (km * 720).round(),
  distanceM: km * 1000,
  kcal: km * 60,
  activeKcal: km * 45,
  maxSpeedMps: 1.6,
  elevationGainM: 12,
  elevationLossM: 8,
  uphillM: 200,
  flatM: km * 1000 - 300,
  downhillM: 100,
  steps: 0,
  points: const [],
);

const _profile = UserProfile(
  name: 'Yedek',
  sex: Sex.female,
  age: 30,
  heightCm: 165,
  weightKg: 60,
  dailyGoalKm: 4,
);

Uint8List _bytes(Object json) =>
    Uint8List.fromList(utf8.encode(jsonEncode(json)));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  DateTime daysAgo(int n) =>
      DateTime(today.year, today.month, today.day - n, 9);

  group('BackupData', () {
    test('kaydedip geri okuyunca her şey aynı kalır', () {
      final ledger = StreakLedger(settledThrough: daysAgo(1))
        ..streak = 9
        ..shields = 2
        ..towardShield = 2;
      final d = BackupData(
        createdAt: DateTime(2026, 12, 1, 20, 15),
        profile: _profile,
        settings: {'themeMode': 'dark', 'dailyStepGoal': 9000},
        featuresOn: {'walkDetection': true, 'healthConnect': false},
        ledger: ledger,
        walks: [_walk('a', daysAgo(2), 3), _walk('b', daysAgo(1), 5)],
      );
      final back = BackupData.decode(d.encode());
      expect(back.createdAt, DateTime(2026, 12, 1, 20, 15));
      expect(back.profile?.name, 'Yedek');
      expect(back.profile?.sex, Sex.female);
      expect(back.settings['dailyStepGoal'], 9000);
      expect(back.featuresOn, {'walkDetection': true, 'healthConnect': false});
      expect(back.ledger?.streak, 9);
      expect(back.ledger?.shields, 2);
      expect(back.walks.map((w) => w.id), ['b', 'a']); // yeniden eskiye
      expect(back.walks.first.elevationGainM, 12);
      expect(back.totalKm, closeTo(8, 1e-9));
      expect(back.skippedWalks, 0);
    });

    test('JSON olmayan dosya anlaşılır hata verir', () {
      expect(
        () => BackupData.decode(Uint8List.fromList([0xFF, 0xD8, 0x00])),
        throwsA(
          isA<BackupException>().having(
            (e) => e.message,
            'message',
            contains('okunamadı'),
          ),
        ),
      );
    });

    test('başka bir JSON dosyası reddedilir', () {
      expect(
        () => BackupData.decode(_bytes({'walks': []})),
        throwsA(
          isA<BackupException>().having(
            (e) => e.message,
            'message',
            'Bu bir Patika yedek dosyası değil.',
          ),
        ),
      );
      expect(
        () => BackupData.decode(_bytes([1, 2, 3])),
        throwsA(isA<BackupException>()),
      );
    });

    test('daha yeni sürümün yedeği güncelleme ister', () {
      expect(
        () => BackupData.decode(
          _bytes({'format': 'patika-backup', 'version': 99, 'walks': []}),
        ),
        throwsA(
          isA<BackupException>().having(
            (e) => e.message,
            'message',
            contains('güncelle'),
          ),
        ),
      );
    });

    test('bozuk yürüyüşler atlanır, gerisi okunur', () {
      final good = _walk('ok', daysAgo(1), 2).toJson();
      final d = BackupData.decode(
        _bytes({
          'format': 'patika-backup',
          'version': 1,
          'walks': [
            good,
            {'id': 'bozuk'},
            'metin',
          ],
          'profile': {'name': 3},
          'streak': 'yok',
        }),
      );
      expect(d.walks.map((w) => w.id), ['ok']);
      expect(d.skippedWalks, 2);
      expect(d.profile, isNull);
      expect(d.ledger, isNull);
    });

    test('isolate ile kodlama/çözme aynı sonucu verir', () async {
      final d = BackupData(
        createdAt: DateTime(2026, 1, 1),
        walks: [_walk('x', daysAgo(1), 1)],
      );
      final back = await decodeBackup(await encodeBackup(d));
      expect(back.walks.single.id, 'x');
    });
  });

  group('birleştirme', () {
    test('aynı yürüyüş iki kez eklenmez', () {
      final cur = [_walk('a', daysAgo(1), 3), _walk('b', daysAgo(3), 2)];
      final inc = [_walk('b', daysAgo(3), 2), _walk('c', daysAgo(2), 4)];
      final m = mergeWalks(cur, inc);
      expect(m.added, 1);
      expect(m.walks.map((w) => w.id), ['a', 'c', 'b']);
    });

    test('seri: uzun olan, eşitse kalkanı çok olan kalır', () {
      StreakLedger l(int streak, int shields) =>
          StreakLedger(settledThrough: daysAgo(1))
            ..streak = streak
            ..shields = shields;
      final cur = l(3, 0);
      expect(pickLedger(cur, null), same(cur));
      final longer = l(10, 0);
      expect(pickLedger(cur, longer), same(longer));
      expect(pickLedger(longer, cur), same(longer));
      final shielded = l(3, 2);
      expect(pickLedger(cur, shielded), same(shielded));
      expect(pickLedger(cur, l(3, 0)), same(cur));
    });
  });

  group('AppState geri yükleme', () {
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
              'backupSave' || 'backupWriteFolder' => true,
              'backupPickFolder' => {
                'uri': 'content://tree/1',
                'name': 'Drive',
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

    BackupData backup() => BackupData(
      createdAt: daysAgo(5),
      profile: _profile,
      settings: {
        'themeMode': 'dark',
        'autoPause': false,
        'goalType': 'steps',
        'dailyStepGoal': 10000,
        'reminderHour': 21,
        'reminderMinute': 15,
        'bilinmeyen': 'yok sayılır',
      },
      featuresOn: {
        'walkDetection': true,
        'healthConnect': true,
        'streakReminder': false,
      },
      ledger: StreakLedger(settledThrough: daysAgo(6))
        ..streak = 12
        ..shields = 1,
      walks: [_walk('eski1', daysAgo(8), 5), _walk('ortak', daysAgo(6), 5)],
    );

    test('ilk kurulumda (veri yok) her şey yedekten gelir', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = _MemStorage();
      final s = AppState(storage);
      await s.load();
      expect(s.profile, isNull);
      final r = await s.restoreBackup(backup(), replace: true);
      expect(s.profile?.name, 'Yedek');
      expect(s.walks.length, 2);
      expect(storage.saved.length, 2);
      expect(s.themeMode, ThemeMode.dark);
      expect(s.autoPause, isFalse);
      expect(s.goalType, StreakGoalType.steps);
      expect(s.dailyStepGoal, 10000);
      // Eski (v1.0.8) yedekteki tek akşam saati yeni yapıya taşınır.
      expect(s.reminders.single.time, '21:15');
      // İzin isteyen özellikler kendiliğinden açılmaz, kullanıcıya söylenir.
      expect(s.walkDetection, isFalse);
      expect(s.healthSync, isFalse);
      expect(r.reEnable, ['yürüyüş algılama', 'Health Connect']);
      expect(r.total, 2);

      // Kalıcı mı? Yeniden açılınca aynı veriler gelmeli.
      final again = AppState(storage);
      await again.load();
      expect(again.profile?.name, 'Yedek');
      expect(again.dailyStepGoal, 10000);
      expect(again.themeMode, ThemeMode.dark);
    });

    test('birleştirme mevcut profili ve yürüyüşleri korur', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.profile': jsonEncode({
          'name': 'Şimdiki',
          'sex': 'male',
          'age': 21,
          'heightCm': 178,
          'weightKg': 75,
          'dailyGoalKm': 5,
        }),
        'flutter.dailyStepGoal': 7000,
      });
      final storage = _MemStorage()
        ..saved = [_walk('yeni', daysAgo(1), 6), _walk('ortak', daysAgo(6), 5)];
      final s = AppState(storage);
      await s.load();
      final r = await s.restoreBackup(backup(), replace: false);
      expect(r.added, 1);
      expect(s.walks.map((w) => w.id), ['yeni', 'ortak', 'eski1']);
      expect(s.profile?.name, 'Şimdiki');
      expect(s.dailyStepGoal, 7000); // ayarlar birleştirmede değişmez
    });

    test('değiştirme eski yürüyüşleri siler, HC kayıtlarını ayıklar', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.hcSynced': ['ortak', 'silinecek'],
      });
      final storage = _MemStorage()
        ..saved = [_walk('silinecek', daysAgo(1), 6)];
      final s = AppState(storage);
      await s.load();
      await s.restoreBackup(backup(), replace: true);
      expect(s.walks.map((w) => w.id), ['ortak', 'eski1']);
      expect(s.hcSynced, {'ortak'});
    });

    test('dışa aktarım son yedek zamanını yazar', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = _MemStorage()..saved = [_walk('a', daysAgo(1), 3)];
      final s = AppState(storage);
      await s.load();
      expect(s.lastBackupAt, isNull);
      expect(await s.exportBackup(), isTrue);
      expect(s.lastBackupAt, isNotNull);
      final save = calls.singleWhere((c) => c.method == 'backupSave');
      expect(save.arguments['name'], startsWith('Patika-yedek-'));
      final d = BackupData.decode(save.arguments['bytes'] as Uint8List);
      expect(d.walks.single.id, 'a');
    });

    test('otomatik yedek her yürüyüşten sonra klasöre yazar', () async {
      SharedPreferences.setMockInitialValues({});
      final s = AppState(_MemStorage());
      await s.load();
      expect(await s.enableAutoBackup(), isTrue);
      expect(s.autoBackupFolder, 'Drive');
      calls.clear();
      await s.addWalk(_walk('z', DateTime.now(), 2));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final w = calls.lastWhere((c) => c.method == 'backupWriteFolder');
      expect(w.arguments['uri'], 'content://tree/1');
      expect(w.arguments['name'], AppState.autoBackupFileName);
      final d = BackupData.decode(w.arguments['bytes'] as Uint8List);
      expect(d.walks.map((x) => x.id), ['z']);

      await s.disableAutoBackup();
      expect(s.autoBackupUri, isNull);
      expect(calls.any((c) => c.method == 'backupReleaseFolder'), isTrue);
    });
  });
}
