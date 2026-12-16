import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patika/models/walk.dart';
import 'package:patika/services/health_connect.dart';
import 'package:patika/services/storage.dart';
import 'package:patika/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Yürüyüşleri dosya yerine bellekte tutan depo.
class _MemStorage extends Storage {
  List<Walk> saved = [];
  @override
  Future<List<Walk>> loadWalks() async => List.of(saved);
  @override
  Future<void> saveWalks(List<Walk> walks) async => saved = List.of(walks);
}

Walk _walk(String id, DateTime start, {int durationSec = 600}) => Walk(
  id: id,
  startedAt: start,
  durationSec: durationSec,
  distanceM: 800,
  kcal: 60,
  activeKcal: 45,
  maxSpeedMps: 1.6,
  elevationGainM: 12,
  elevationLossM: 3,
  uphillM: 200,
  flatM: 500,
  downhillM: 100,
  steps: 1100,
  points: const [
    TrackPoint(
      lat: 39.9,
      lng: 32.8,
      altitude: 900,
      distance: 0,
      elapsedSec: 0,
      grade: 0,
      speed: 0,
    ),
    TrackPoint(
      lat: 39.901,
      lng: 32.8,
      altitude: 905,
      distance: 111,
      elapsedSec: 80,
      grade: 0.04,
      speed: 1.4,
    ),
  ],
  endedAt: start.add(Duration(seconds: durationSec + 120)),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('patika/native');
  final calls = <MethodCall>[];
  late Map<String, bool> granted;

  setUp(() {
    calls.clear();
    granted = {'write': true, 'route': true, 'steps': true};
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'hcStatus' => 'available',
            'hcPermissions' || 'hcRequestPermissions' => granted,
            'hcWriteWalk' => granted['write'],
            'hcDeleteWalk' => true,
            'hcTodaySteps' => 4321,
            _ => null,
          };
        });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<AppState> makeState(List<Walk> walks) async {
    final storage = _MemStorage()..saved = walks;
    final s = AppState(storage);
    await s.load();
    return s;
  }

  test('bağlanınca geçmiş yürüyüşler eskiden yeniye aktarılır', () async {
    final s = await makeState([
      _walk('b', DateTime(2026, 12, 16, 10)),
      _walk('a', DateTime(2026, 12, 15, 10)),
    ]);
    final (p, synced) = await s.connectHealth();
    expect(p.write && p.route && p.steps, isTrue);
    expect(synced, 2);
    expect(s.healthConnected, isTrue);
    expect(s.todaySteps, 4321);
    final written = calls.where((c) => c.method == 'hcWriteWalk').toList();
    expect(written.map((c) => c.arguments['id']), ['a', 'b']);

    // Ayar kalıcı: uygulama yeniden açıldığında tekrar aktarmaz.
    calls.clear();
    final again = AppState(_MemStorage()..saved = s.walks);
    await again.load();
    await again.refreshHealth();
    expect(again.healthConnected, isTrue);
    expect(calls.where((c) => c.method == 'hcWriteWalk'), isEmpty);
  });

  test('yazılan veri: gerçek bitiş zamanı ve rota zamanları', () async {
    final start = DateTime(2026, 12, 16, 10);
    final s = await makeState([_walk('x', start)]);
    await s.connectHealth();
    final args =
        calls.firstWhere((c) => c.method == 'hcWriteWalk').arguments
            as Map<Object?, Object?>;
    expect(args['start'], start.millisecondsSinceEpoch);
    // Duraklamalar dahil bitiş (600 sn hareket + 120 sn mola).
    expect(
      args['end'],
      start.add(const Duration(seconds: 720)).millisecondsSinceEpoch,
    );
    final pts = args['points'] as List<Object?>;
    expect((pts[1] as List)[0], start.millisecondsSinceEpoch + 80 * 1000);
    expect(args['activeKcal'], 45);
  });

  test('yeni yürüyüş kaydedilince otomatik aktarılır', () async {
    final s = await makeState([]);
    await s.connectHealth();
    await s.addWalk(_walk('n', DateTime(2026, 12, 16, 11)));
    await pumpEventQueue();
    expect(s.hcSynced, contains('n'));
  });

  test('silinen yürüyüş Health Connect\'ten de silinir', () async {
    final s = await makeState([_walk('d', DateTime(2026, 12, 16, 9))]);
    await s.connectHealth();
    await s.deleteWalk('d');
    expect(
      calls.where((c) => c.method == 'hcDeleteWalk').single.arguments['id'],
      'd',
    );
    expect(s.hcSynced, isEmpty);
  });

  test('izinler Health Connect\'ten kaldırılırsa bağlı görünmez', () async {
    final s = await makeState([]);
    await s.connectHealth();
    granted = {'write': false, 'route': false, 'steps': false};
    await s.refreshHealth();
    expect(s.healthConnected, isFalse);
    expect(s.todaySteps, isNull);
  });

  test('izin reddedilirse bağlanmış sayılmaz, hiçbir şey yazılmaz', () async {
    granted = {'write': false, 'route': false, 'steps': false};
    final s = await makeState([_walk('a', DateTime(2026, 12, 15))]);
    final (p, synced) = await s.connectHealth();
    expect(p.any, isFalse);
    expect(synced, 0);
    expect(s.healthSync, isFalse);
  });

  test('izin ekranı açılamazsa bu reddetmekten ayrı raporlanır', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'hcRequestPermissions') {
            throw PlatformException(code: 'hc', message: 'No Activity found');
          }
          return null;
        });
    final s = await makeState([]);
    final (p, _) = await s.connectHealth();
    expect(p.any, isFalse);
    expect(s.hcRequestError, 'No Activity found');
  });

  test('reddedince hata yok, sadece izin yok', () async {
    granted = {'write': false, 'route': false, 'steps': false};
    final s = await makeState([]);
    await s.connectHealth();
    expect(s.hcRequestError, isNull);
  });

  test('yalnızca adım izni: okur ama yazmaz', () async {
    granted = {'write': false, 'route': false, 'steps': true};
    final s = await makeState([_walk('a', DateTime(2026, 12, 15))]);
    final (_, synced) = await s.connectHealth();
    expect(synced, 0);
    expect(s.todaySteps, 4321);
    expect(calls.where((c) => c.method == 'hcWriteWalk'), isEmpty);
  });

  test('endedAt JSON\'da korunur; eski kayıtta başlangıç + süre olur', () {
    final w = _walk('j', DateTime(2026, 12, 16, 8));
    final back = Walk.fromJson(w.toJson());
    expect(back.endedAt, w.endedAt);

    final legacy = w.toJson()..remove('endedAt');
    expect(
      Walk.fromJson(legacy).endedAt,
      DateTime(2026, 12, 16, 8).add(const Duration(seconds: 600)),
    );
  });

  test('HcPermissions eksik haritayı güvenle okur', () {
    expect(HcPermissions.fromMap(null).any, isFalse);
    expect(HcPermissions.fromMap({'steps': true}).steps, isTrue);
  });
}
