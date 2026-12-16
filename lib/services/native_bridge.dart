import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Bildirimden gelen eylem türleri.
enum NativeActionType {
  /// "Başlat" butonuna basıldı: yürüyüşü hemen başlat.
  start,

  /// Yürüyüş algılama bildiriminin kendisine dokunuldu: onay sor.
  detected,

  /// "Bitir" butonuna basıldı.
  finish,

  /// "Devam ediyorum" butonuna basıldı.
  keepGoing,

  /// Health Connect gizlilik açıklamasını istedi.
  privacy,
}

class NativeAction {
  const NativeAction(this.type, {this.detectedAt, this.steps = 0});

  final NativeActionType type;

  /// Yürüyüşün algılandığı (başladığı) an.
  final DateTime? detectedAt;

  /// Algılamadan bu yana atılan adım (adım sayacı yoksa 0).
  final int steps;

  /// Geriye dönük eklenecek süre.
  int get backfillSec {
    final d = detectedAt;
    if (d == null) return 0;
    final s = DateTime.now().difference(d).inSeconds;
    return s.clamp(0, 3600);
  }

  static NativeAction? fromMap(Map<dynamic, dynamic>? m) {
    if (m == null) return null;
    final type = switch (m['type']) {
      'start' => NativeActionType.start,
      'detected' => NativeActionType.detected,
      'finish' => NativeActionType.finish,
      'continue' => NativeActionType.keepGoing,
      'privacy' => NativeActionType.privacy,
      _ => null,
    };
    if (type == null) return null;
    final at = (m['detectedAt'] as num?)?.toInt() ?? 0;
    return NativeAction(
      type,
      detectedAt: at > 0 ? DateTime.fromMillisecondsSinceEpoch(at) : null,
      steps: (m['steps'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Android tarafındaki (Kotlin) yürüyüş algılama ve bildirimlerle konuşur.
///
/// Algılama Google'ın Activity Recognition Transition API'si ile yapılır:
/// konum (GPS) kullanmaz, telefonun düşük enerjili hareket sensörlerine
/// dayanır ve uygulama kapalıyken de çalışır.
class NativeBridge {
  NativeBridge._() {
    if (isSupported) _channel.setMethodCallHandler(_onCall);
  }

  static final NativeBridge instance = NativeBridge._();

  static const _channel = MethodChannel('patika/native');

  final _actions = StreamController<NativeAction>.broadcast();

  /// Uygulama açıkken bildirimden gelen eylemler.
  Stream<NativeAction> get actions => _actions.stream;

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<dynamic> _onCall(MethodCall call) async {
    if (call.method == 'onAction') {
      final a = NativeAction.fromMap(call.arguments as Map?);
      if (a != null) _actions.add(a);
    }
    return null;
  }

  /// Uygulama bir bildirimle açıldıysa o eylemi (bir kez) döner.
  Future<NativeAction?> takeLaunchAction() async {
    if (!isSupported) return null;
    try {
      final m = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'takeLaunchAction',
      );
      return NativeAction.fromMap(m);
    } catch (_) {
      return null;
    }
  }

  /// Gerekli izinleri ister. Sonuç: null = her şey tamam, aksi halde
  /// kullanıcıya gösterilecek açıklama.
  Future<String?> requestDetectionPermissions() async {
    if (!isSupported) return 'Bu özellik şimdilik yalnızca Android\'de var.';
    final activity = await Permission.activityRecognition.request();
    if (!activity.isGranted) {
      return activity.isPermanentlyDenied
          ? 'Fiziksel aktivite izni kapalı. Ayarlar > Uygulamalar > Patika > '
                'İzinler kısmından açabilirsin.'
          : 'Yürüyüşünü algılayabilmem için "Fiziksel aktivite" izni gerekiyor.';
    }
    // Bildirim izni (Android 13+). Reddedilirse algılama çalışır ama
    // haber veremeyiz, o yüzden bunu da şart koşuyoruz.
    final notif = await Permission.notification.request();
    if (!notif.isGranted) {
      return 'Yürüyüş başladığında haber verebilmem için bildirim izni gerekiyor.';
    }
    return null;
  }

  /// Bildirim izni (Android 13+). Verilmezse hata mesajı döner.
  Future<String?> requestNotificationPermission() async {
    if (!isSupported) return null;
    final s = await Permission.notification.request();
    if (s.isGranted) return null;
    return s.isPermanentlyDenied
        ? 'Bildirim izni kapalı. Ayarlar > Uygulamalar > Patika > Bildirimler '
              'kısmından açabilirsin.'
        : 'Hatırlatma gönderebilmem için bildirim izni gerekiyor.';
  }

  /// Hatırlatmaların ayarını ve kullanıcının güncel durumunu Android'e
  /// bildirir; metin bildirim anında bu bilgiyle seçilir.
  Future<void> syncReminders(Map<String, Object?> data) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('syncReminders', data);
    } catch (_) {}
  }

  /// Gösterilen hatırlatma bildirimini kaldırır (hedef tamamlandı).
  Future<void> cancelReminder() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('cancelReminder');
    } catch (_) {}
  }

  /// Şu anki duruma göre örnek bir hatırlatma gösterir. Hedef bugün
  /// tamamsa "done" döner.
  Future<String?> testReminder() async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<String>('testReminder');
    } catch (_) {
      return null;
    }
  }

  Future<bool> enableDetection() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('enableDetection') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> disableDetection() => _invoke('disableDetection');

  /// Takip sürerken algılama bildirimleri susturulur.
  Future<void> setTracking(bool active) =>
      _invoke('setTracking', {'active': active});

  /// "Durdun gibi görünüyor, bitireyim mi?" bildirimi.
  Future<void> showStopPrompt() => _invoke('showStopPrompt');

  Future<void> cancelStopPrompt() => _invoke('cancelStopPrompt');

  Future<void> _invoke(String method, [Object? args]) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>(method, args);
    } catch (_) {
      // Yerel taraf yoksa (ör. testler) sessizce geç.
    }
  }
}
