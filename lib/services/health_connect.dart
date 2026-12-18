import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/walk.dart';

/// Health Connect'in cihazdaki durumu.
enum HcAvailability {
  /// Kullanılabilir.
  available,

  /// Yüklü ama güncellenmesi gerekiyor (Android 13 ve öncesi).
  needsUpdate,

  /// Yüklü değil ya da bu cihazda desteklenmiyor.
  unavailable,
}

/// Patika'nın Health Connect'te sahip olduğu izinler.
@immutable
class HcPermissions {
  const HcPermissions({
    this.write = false,
    this.route = false,
    this.steps = false,
  });

  /// Yürüyüşleri (oturum, mesafe, kalori, tırmanış) yazabilir.
  final bool write;

  /// Yürüyüşün rotasını da yazabilir.
  final bool route;

  /// Günlük adımı okuyabilir.
  final bool steps;

  bool get any => write || steps;

  static const none = HcPermissions();

  static HcPermissions fromMap(Map<dynamic, dynamic>? m) => HcPermissions(
    write: m?['write'] == true,
    route: m?['route'] == true,
    steps: m?['steps'] == true,
  );
}

/// Android Health Connect ile konuşur (Kotlin: HealthConnectBridge).
///
/// Samsung Health, Google Fit, akıllı saatler ve diğer sağlık uygulamaları
/// verilerini Health Connect'te toplar. Patika yürüyüşleri oraya yazar ve
/// bugünkü toplam adımı oradan okur. Her şey cihazda kalır; sunucu yoktur.
class HealthConnect {
  HealthConnect._();

  static final HealthConnect instance = HealthConnect._();

  static const _channel = MethodChannel('patika/native');

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Son çağrıda oluşan hata (izin reddiyle karışmasın diye ayrı tutulur).
  String? lastError;

  Future<T?> _call<T>(String method, [Object? args]) async {
    if (!isSupported) return null;
    lastError = null;
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      lastError = e.message ?? e.code;
      debugPrint('Health Connect $method: $e');
      return null;
    } catch (e) {
      lastError = '$e';
      debugPrint('Health Connect $method: $e');
      return null;
    }
  }

  Future<HcAvailability> availability() async {
    return switch (await _call<String>('hcStatus')) {
      'available' => HcAvailability.available,
      'needsUpdate' => HcAvailability.needsUpdate,
      _ => HcAvailability.unavailable,
    };
  }

  Future<HcPermissions> permissions() async => HcPermissions.fromMap(
    await _call<Map<dynamic, dynamic>>('hcPermissions'),
  );

  /// Health Connect'in izin ekranını açar ve sonucu döner.
  Future<HcPermissions> requestPermissions() async => HcPermissions.fromMap(
    await _call<Map<dynamic, dynamic>>('hcRequestPermissions'),
  );

  Future<void> revoke() => _call<void>('hcRevoke');

  /// Yürüyüşü yazar. Aynı yürüyüş tekrar yazılırsa kopya oluşmaz.
  Future<bool> writeWalk(Walk w) async {
    final start = w.startedAt;
    final points = [
      for (final p in w.points)
        [
          start.add(Duration(seconds: p.elapsedSec)).millisecondsSinceEpoch,
          p.lat,
          p.lng,
          p.altitude,
        ],
    ];
    final ok = await _call<bool>('hcWriteWalk', {
      'id': w.id,
      'start': start.millisecondsSinceEpoch,
      'end': w.endedAt.millisecondsSinceEpoch,
      'distanceM': w.distanceM,
      'kcal': w.kcal,
      'activeKcal': w.activeKcal,
      'elevationGainM': w.elevationGainM,
      'points': points,
    });
    return ok == true;
  }

  Future<bool> deleteWalk(String id) async =>
      await _call<bool>('hcDeleteWalk', {'id': id}) == true;

  /// Bugün atılan toplam adım (tüm kaynaklar). İzin/erişim yoksa null.
  Future<int?> todaySteps() async =>
      (await _call<num>('hcTodaySteps'))?.toInt();

  /// [from] gününden bugüne her günün adımı ("yyyy-MM-dd" → adım).
  Future<Map<String, int>> stepsByDay(DateTime from) async {
    final m = await _call<Map<dynamic, dynamic>>('hcStepsByDay', {
      'from': from.millisecondsSinceEpoch,
    });
    return {
      for (final e in (m ?? const {}).entries)
        e.key as String: (e.value as num).toInt(),
    };
  }

  /// [from]–[to] arası adımlar, [minutes] dakikalık dilimlerle: dilimin
  /// başlangıcı → adım. Adımı olmayan dilimler eksik olabilir.
  Future<Map<DateTime, int>> stepsBuckets(
    DateTime from,
    DateTime to, {
    int minutes = 10,
  }) async {
    final m = await _call<Map<dynamic, dynamic>>('hcStepsBuckets', {
      'from': from.millisecondsSinceEpoch,
      'to': to.millisecondsSinceEpoch,
      'minutes': minutes,
    });
    return {
      for (final e in (m ?? const {}).entries)
        DateTime.fromMillisecondsSinceEpoch((e.key as num).toInt()):
            (e.value as num).toInt(),
    };
  }

  Future<bool> openSettings() async =>
      await _call<bool>('hcOpenSettings') == true;

  Future<bool> openInstall() async =>
      await _call<bool>('hcOpenInstall') == true;
}
