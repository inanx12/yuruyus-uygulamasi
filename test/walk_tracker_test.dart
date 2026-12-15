import 'package:flutter_test/flutter_test.dart';
import 'package:patika/models/user_profile.dart';
import 'package:patika/services/walk_tracker.dart';

void main() {
  const profile = UserProfile(
    name: '',
    sex: Sex.female,
    age: 30,
    heightCm: 165,
    weightKg: 60,
  );

  /// Kuzeye doğru sabit hızla, verilen eğimle yürüyüş simülasyonu.
  WalkTracker simulate({
    required double speed,
    required double grade,
    int seconds = 300,
  }) {
    final tr = WalkTracker(profile)..status = TrackerStatus.running;
    final t0 = DateTime(2026, 1, 1, 10);
    const metersPerDegLat = 111195.0;
    for (var s = 0; s <= seconds; s++) {
      final d = speed * s;
      tr.onFix(
        GpsFix(
          lat: 39.9 + d / metersPerDegLat,
          lng: 32.8,
          altitude: 900 + d * grade,
          accuracy: 5,
          speed: speed,
          speedAccuracy: 0.5,
          time: t0.add(Duration(seconds: s)),
        ),
      );
      tr.tick(1);
    }
    return tr;
  }

  test('düz yolda mesafe ve hız doğru ölçülür', () {
    final tr = simulate(speed: 1.4, grade: 0);
    expect(tr.distanceM, closeTo(1.4 * 300, 10));
    expect(tr.speedKmh, closeTo(5.04, 0.2));
    expect(tr.grade.abs(), lessThan(0.01));
    expect(tr.flatM, greaterThan(tr.distanceM * 0.95));
    expect(tr.elapsedSec, 301);
  });

  test('yokuş yukarı algılanır ve daha çok kalori yakılır', () {
    final up = simulate(speed: 1.4, grade: 0.08);
    final flat = simulate(speed: 1.4, grade: 0);
    expect(up.grade, closeTo(0.08, 0.015));
    expect(up.uphillM, greaterThan(up.distanceM * 0.8));
    expect(up.elevationGainM, closeTo(1.4 * 300 * 0.08, 6));
    expect(up.kcal, greaterThan(flat.kcal * 1.4));
  });

  test('yokuş aşağı algılanır', () {
    final down = simulate(speed: 1.4, grade: -0.06);
    expect(down.grade, closeTo(-0.06, 0.015));
    expect(down.downhillM, greaterThan(down.distanceM * 0.8));
    expect(down.elevationLossM, greaterThan(20));
  });

  test('dururken GPS titremesi mesafeye eklenmez', () {
    final tr = WalkTracker(profile)..status = TrackerStatus.running;
    final t0 = DateTime(2026, 1, 1, 10);
    for (var s = 0; s < 120; s++) {
      tr.onFix(
        GpsFix(
          lat: 39.9 + (s.isEven ? 0.00001 : -0.00001), // ~1 m titreme
          lng: 32.8,
          altitude: 900,
          accuracy: 8,
          speed: 0,
          speedAccuracy: 0.3,
          time: t0.add(Duration(seconds: s)),
        ),
      );
    }
    expect(tr.distanceM, lessThan(1));
    expect(tr.speedMps, 0);
  });

  test('duraklatıldığında süre ve mesafe artmaz', () {
    final tr = simulate(speed: 1.4, grade: 0, seconds: 60);
    final d = tr.distanceM, e = tr.elapsedSec;
    tr.pause();
    tr.tick(1);
    tr.onFix(
      GpsFix(
        lat: 40.5,
        lng: 32.8,
        altitude: 900,
        accuracy: 5,
        speed: 1.4,
        speedAccuracy: 0.5,
        time: DateTime(2026, 1, 1, 11),
      ),
    );
    expect(tr.distanceM, d);
    expect(tr.elapsedSec, e);
  });

  test('finish() yürüyüş kaydı üretir', () {
    final tr = simulate(speed: 1.3, grade: 0.04, seconds: 120);
    final w = tr.finish();
    expect(w.distanceM, tr.distanceM);
    expect(w.points, isNotEmpty);
    expect(w.steps, greaterThan(100));
    expect(w.avgSpeedKmh, closeTo(4.7, 0.3));
  });
}
