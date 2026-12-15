import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../models/user_profile.dart';
import '../models/walk.dart';
import 'calorie_calculator.dart';

enum TrackerStatus { idle, running, paused }

/// Platformdan bağımsız GPS ölçümü (test edilebilirlik için).
class GpsFix {
  const GpsFix({
    required this.lat,
    required this.lng,
    required this.altitude,
    required this.accuracy,
    required this.speed,
    required this.speedAccuracy,
    required this.time,
  });

  final double lat;
  final double lng;
  final double altitude;
  final double accuracy;
  final double speed;
  final double speedAccuracy;
  final DateTime time;

  factory GpsFix.fromPosition(Position p) => GpsFix(
    lat: p.latitude,
    lng: p.longitude,
    altitude: p.altitude,
    accuracy: p.accuracy,
    speed: p.speed,
    speedAccuracy: p.speedAccuracy,
    time: p.timestamp,
  );
}

/// Yürüyüşü canlı takip eder: mesafe, hız, süre, eğim, yükseklik, kalori.
///
/// Gürültü filtreleri:
/// * Doğruluğu 30 m'den kötü GPS noktaları atılır.
/// * Dururken GPS "titremesi" mesafeye eklenmez.
/// * Yükseklik için varsa **barometre** (çok daha hassas), yoksa GPS
///   yüksekliği kullanılır; ikisi de üstel ortalama ile yumuşatılır.
/// * Eğim, en az 20-30 m'lik yatay parçalar üzerinden hesaplanır.
class WalkTracker extends ChangeNotifier {
  WalkTracker(this.profile) : _calc = CalorieCalculator(profile);

  final UserProfile profile;
  final CalorieCalculator _calc;

  TrackerStatus status = TrackerStatus.idle;
  DateTime? startedAt;

  // Canlı metrikler
  int elapsedSec = 0;
  double distanceM = 0;
  double kcal = 0;
  double activeKcal = 0;
  double speedMps = 0;
  double maxSpeedMps = 0;
  double grade = 0;
  double elevationGainM = 0;
  double elevationLossM = 0;
  double? altitudeM;
  double uphillM = 0, flatM = 0, downhillM = 0;
  double? accuracyM;
  bool usingBarometer = false;
  String? error;

  final List<TrackPoint> points = [];

  /// Son konum (harita için) — mesafe filtresinden geçmese bile güncellenir.
  double? lastLat, lastLng;

  StreamSubscription<Position>? _posSub;
  StreamSubscription<BarometerEvent>? _baroSub;
  Timer? _ticker;

  // İç durum
  GpsFix? _lastAccepted;
  DateTime? _lastFixTime;
  double? _smoothAlt;
  double? _baroAlt;
  double? _baroOffset; // GPS ile barometre yüksekliği arasındaki fark
  double? _segStartAlt;
  double _segDist = 0;
  double? _gainRefAlt;

  Terrain get terrain => terrainOf(grade);
  double get speedKmh => speedMps * 3.6;
  double get avgSpeedKmh => elapsedSec == 0 ? 0 : distanceM / elapsedSec * 3.6;
  int get estimatedSteps {
    final stride =
        profile.heightCm / 100 * (profile.sex == Sex.male ? 0.415 : 0.413);
    return (distanceM / stride).round();
  }

  // ------------------------------------------------------------------
  // Platform bağlantısı
  // ------------------------------------------------------------------

  /// İzinleri kontrol eder. Sorun varsa kullanıcıya gösterilecek mesajı döner.
  static Future<String?> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return 'Konum servisi kapalı. Lütfen telefonunun konumunu (GPS) aç.';
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied) {
      return 'Rotanı ve hızını ölçebilmem için konum izni gerekiyor.';
    }
    if (perm == LocationPermission.deniedForever) {
      return 'Konum izni kalıcı olarak reddedilmiş. Ayarlar > Uygulamalar > '
          'Patika > İzinler kısmından konuma izin ver.';
    }
    return null;
  }

  LocationSettings _locationSettings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 1),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Patika yürüyüşünü kaydediyor 🚶',
          notificationText:
              'Ekran kapalıyken de rotan, hızın ve kalorin ölçülüyor.',
          notificationChannelName: 'Yürüyüş takibi',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        activityType: ActivityType.fitness,
        distanceFilter: 0,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.best);
  }

  Future<void> start() async {
    if (status != TrackerStatus.idle) return;
    status = TrackerStatus.running;
    startedAt = DateTime.now();
    notifyListeners();

    _posSub =
        Geolocator.getPositionStream(locationSettings: _locationSettings())
            .listen(
              (p) => onFix(GpsFix.fromPosition(p)),
              onError: (Object e) {
                error = 'GPS hatası: $e';
                notifyListeners();
              },
            );

    try {
      _baroSub = barometerEventStream(samplingPeriod: SensorInterval.uiInterval)
          .listen(
            (e) => onPressure(e.pressure),
            onError: (_) => _baroSub?.cancel(),
            cancelOnError: true,
          );
    } catch (_) {
      // Barometre yok, GPS yüksekliği kullanılacak.
    }

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => tick(1));
  }

  void pause() {
    if (status != TrackerStatus.running) return;
    status = TrackerStatus.paused;
    speedMps = 0;
    notifyListeners();
  }

  void resume() {
    if (status != TrackerStatus.paused) return;
    status = TrackerStatus.running;
    // Duraklatma sırasında yürünen yolu "ışınlanma" olarak saymamak için
    // referans noktasını sıfırla.
    _lastAccepted = null;
    _segStartAlt = _smoothAlt;
    _segDist = 0;
    notifyListeners();
  }

  /// Takibi bitirir ve kaydedilecek yürüyüşü döner.
  Walk finish() {
    _posSub?.cancel();
    _baroSub?.cancel();
    _ticker?.cancel();
    status = TrackerStatus.idle;
    final w = Walk(
      id: (startedAt ?? DateTime.now()).millisecondsSinceEpoch.toString(),
      startedAt: startedAt ?? DateTime.now(),
      durationSec: elapsedSec,
      distanceM: distanceM,
      kcal: kcal,
      activeKcal: activeKcal,
      maxSpeedMps: maxSpeedMps,
      elevationGainM: elevationGainM,
      elevationLossM: elevationLossM,
      uphillM: uphillM,
      flatM: flatM,
      downhillM: downhillM,
      steps: estimatedSteps,
      points: List.of(points),
    );
    return w;
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _baroSub?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  // ------------------------------------------------------------------
  // Hesaplama çekirdeği (birim testlerle doğrulanır)
  // ------------------------------------------------------------------

  /// Barometreden gelen basınç (hPa).
  @visibleForTesting
  void onPressure(double hPa) {
    if (hPa <= 0) return;
    // Uluslararası standart atmosfer formülü.
    final alt = 44330.0 * (1 - math.pow(hPa / 1013.25, 0.1903));
    _baroAlt = _baroAlt == null ? alt : _baroAlt! * 0.8 + alt * 0.2;
    usingBarometer = true;
  }

  /// Her saniye çağrılır: süre ve kalori burada birikir.
  @visibleForTesting
  void tick(double dtSec) {
    if (status != TrackerStatus.running) return;
    elapsedSec += dtSec.round();

    // 6 sn'den uzun süredir GPS gelmiyorsa hız yavaşça sıfıra iner.
    final lastFix = _lastFixTime;
    if (lastFix != null &&
        DateTime.now().difference(lastFix) > const Duration(seconds: 6)) {
      speedMps *= 0.5;
      if (speedMps < 0.2) speedMps = 0;
    }

    kcal += _calc.totalKcal(speedMps, grade, dtSec);
    activeKcal += _calc.activeKcal(speedMps, grade, dtSec);
    notifyListeners();
  }

  /// Yeni bir GPS ölçümünü işler.
  @visibleForTesting
  void onFix(GpsFix fix) {
    lastLat = fix.lat;
    lastLng = fix.lng;
    accuracyM = fix.accuracy;
    _lastFixTime = DateTime.now();

    if (status != TrackerStatus.running) {
      notifyListeners();
      return;
    }
    if (fix.accuracy > 30) {
      notifyListeners();
      return; // çok kötü ölçüm
    }

    // ---- Yükseklik ----
    final rawAlt = _altitudeFor(fix);
    _smoothAlt = _smoothAlt == null
        ? rawAlt
        : _smoothAlt! * (usingBarometer ? 0.6 : 0.8) +
              rawAlt * (usingBarometer ? 0.4 : 0.2);
    altitudeM = _smoothAlt;
    _segStartAlt ??= _smoothAlt;
    _gainRefAlt ??= _smoothAlt;

    final prev = _lastAccepted;
    if (prev == null) {
      _lastAccepted = fix;
      _addPoint(fix);
      notifyListeners();
      return;
    }

    final d = Geolocator.distanceBetween(prev.lat, prev.lng, fix.lat, fix.lng);
    final dt = fix.time.difference(prev.time).inMilliseconds / 1000.0;

    // ---- Hız ----
    double measured;
    if (fix.speed >= 0 && (fix.speedAccuracy == 0 || fix.speedAccuracy < 1.5)) {
      measured = fix.speed; // Doppler hızı: en doğru kaynak
    } else {
      measured = dt > 0 ? d / dt : speedMps;
    }
    if (measured < 0.3) measured = 0;
    measured = math.min(measured, 12); // 43 km/s üstü GPS hatasıdır
    speedMps = speedMps * 0.6 + measured * 0.4;
    if (speedMps < 0.15) speedMps = 0;
    if (distanceM > 50 && speedMps > maxSpeedMps) maxSpeedMps = speedMps;

    // ---- Titreşim filtresi ----
    final jitter = math.max(3.0, fix.accuracy * 0.5);
    if (d < jitter && measured < 0.5) {
      notifyListeners();
      return;
    }
    if (dt > 0 && d / dt > 15) {
      notifyListeners();
      return; // ışınlanma: GPS sıçraması
    }

    distanceM += d;
    _segDist += d;
    _lastAccepted = fix;

    // ---- Eğim ----
    final segLen = usingBarometer ? 20.0 : 30.0;
    if (_segDist >= segLen) {
      final dh = _smoothAlt! - _segStartAlt!;
      final g = (dh / _segDist).clamp(-0.35, 0.35);
      grade = grade * 0.3 + g * 0.7;
      if (grade.abs() < 0.005) grade = 0;
      _segStartAlt = _smoothAlt;
      _segDist = 0;
    }

    // ---- Yükseklik kazancı/kaybı (histerezisli) ----
    final threshold = usingBarometer ? 1.0 : 3.0;
    final diff = _smoothAlt! - _gainRefAlt!;
    if (diff >= threshold) {
      elevationGainM += diff;
      _gainRefAlt = _smoothAlt;
    } else if (diff <= -threshold) {
      elevationLossM += -diff;
      _gainRefAlt = _smoothAlt;
    }

    switch (terrain) {
      case Terrain.uphill:
        uphillM += d;
      case Terrain.flat:
        flatM += d;
      case Terrain.downhill:
        downhillM += d;
    }

    _addPoint(fix);
    notifyListeners();
  }

  double _altitudeFor(GpsFix fix) {
    final baro = _baroAlt;
    if (usingBarometer && baro != null) {
      // Barometre bağıl yüksekliği çok iyi ölçer; mutlak seviyeyi ilk GPS
      // ölçümüne hizalıyoruz.
      _baroOffset ??= fix.altitude - baro;
      return baro + _baroOffset!;
    }
    return fix.altitude;
  }

  void _addPoint(GpsFix fix) {
    points.add(
      TrackPoint(
        lat: fix.lat,
        lng: fix.lng,
        altitude: _smoothAlt ?? fix.altitude,
        distance: distanceM,
        elapsedSec: elapsedSec,
        grade: grade,
        speed: speedMps,
      ),
    );
  }
}
