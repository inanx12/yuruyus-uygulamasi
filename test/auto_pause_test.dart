import 'package:flutter_test/flutter_test.dart';
import 'package:patika/models/user_profile.dart';
import 'package:patika/services/walk_tracker.dart';

void main() {
  const profile = UserProfile(
    name: '',
    sex: Sex.male,
    age: 25,
    heightCm: 180,
    weightKg: 80,
  );
  final t0 = DateTime(2026, 1, 1, 10);
  const mPerDeg = 111195.0;

  /// [tr] üzerinde [seconds] saniye boyunca [speed] hızla kuzeye yürür.
  /// Hız 0 ise küçük GPS kaymaları üretir.
  double walk(
    WalkTracker tr,
    double startM,
    int startSec,
    int seconds,
    double speed,
  ) {
    var d = startM;
    for (var s = 0; s < seconds; s++) {
      d += speed;
      final drift = speed == 0 ? (s.isEven ? 4.0 : -4.0) : 0.0;
      tr.onFix(
        GpsFix(
          lat: 39.9 + (d + drift) / mPerDeg,
          lng: 32.8,
          altitude: 900,
          accuracy: 12,
          speed: speed,
          speedAccuracy: 0.5,
          time: t0.add(Duration(seconds: startSec + s)),
        ),
      );
      tr.tick(1);
    }
    return d;
  }

  WalkTracker newTracker({bool autoPause = true, bool autoFinish = true}) =>
      WalkTracker(
        profile,
        autoPauseEnabled: autoPause,
        autoFinishEnabled: autoFinish,
      )..status = TrackerStatus.running;

  test('20 sn durunca otomatik duraklar, süre ve mesafe donar', () {
    final tr = newTracker();
    final changes = <bool>[];
    tr.onAutoPauseChanged = changes.add;
    var d = walk(tr, 0, 0, 60, 1.4);
    expect(tr.autoPaused, isFalse);
    d = walk(tr, d, 60, 30, 0);
    expect(tr.autoPaused, isTrue);
    expect(changes, [true]);
    final e = tr.elapsedSec, dist = tr.distanceM;
    walk(tr, d, 90, 60, 0); // kaymalı GPS ile 1 dk daha dur
    expect(tr.elapsedSec, e, reason: 'duraklamada süre işlememeli');
    expect(
      tr.distanceM,
      closeTo(dist, 0.01),
      reason: 'GPS kayması mesafe eklememeli',
    );
  });

  test('tekrar yürüyünce kendiliğinden devam eder', () {
    final tr = newTracker();
    var d = walk(tr, 0, 0, 30, 1.4);
    d = walk(tr, d, 30, 40, 0);
    expect(tr.autoPaused, isTrue);
    final e = tr.elapsedSec;
    walk(tr, d, 70, 30, 1.4);
    expect(tr.autoPaused, isFalse);
    expect(tr.elapsedSec, greaterThan(e + 20));
  });

  test('otomatik duraklatma kapalıysa süre işlemeye devam eder', () {
    final tr = newTracker(autoPause: false);
    var d = walk(tr, 0, 0, 30, 1.4);
    walk(tr, d, 30, 60, 0);
    expect(tr.autoPaused, isFalse);
    expect(tr.elapsedSec, 90);
  });

  test('3 dk durunca bitirme önerir, 10 dk sonunda otomatik bitirir', () {
    final tr = newTracker();
    var suggested = 0, finished = 0;
    tr.onStopSuggested = () => suggested++;
    tr.onAutoFinish = () {
      finished++;
      tr.finish();
    };
    var d = walk(tr, 0, 0, 60, 1.4);
    d = walk(tr, d, 60, WalkTracker.stopSuggestAfterSec + 15, 0);
    expect(suggested, 1);
    expect(tr.stopSuggested, isTrue);
    expect(finished, 0);
    walk(tr, d, 300, WalkTracker.autoFinishAfterSec, 0);
    expect(finished, 1);
    expect(tr.status, TrackerStatus.idle);
  });

  test('"Devam ediyorum" deyince öneri iptal olur, sayaç baştan başlar', () {
    final tr = newTracker();
    var suggested = 0;
    tr.onStopSuggested = () => suggested++;
    var d = walk(tr, 0, 0, 30, 1.4);
    d = walk(tr, d, 30, WalkTracker.stopSuggestAfterSec + 15, 0);
    expect(suggested, 1);
    tr.dismissStopSuggestion();
    expect(tr.stopSuggested, isFalse);
    walk(tr, d, 300, 60, 0);
    expect(suggested, 1, reason: 'hemen tekrar sormamalı');
  });

  test('geriye dönük ekleme: algılanan süre ve adımlar yürüyüşe eklenir', () {
    final tr = WalkTracker(profile);
    tr.startedAt = t0;
    tr.applyBackfill(180, 300);
    expect(tr.elapsedSec, 180);
    expect(tr.backfilledSteps, 300);
    expect(tr.distanceM, closeTo(300 * tr.strideM, 0.01));
    expect(tr.startedAt, t0.subtract(const Duration(minutes: 3)));
    expect(tr.kcal, greaterThan(10));
    expect(tr.estimatedSteps, closeTo(300, 1));
  });

  test('adım sayacı yoksa ortalama yürüyüş hızı varsayılır', () {
    final tr = WalkTracker(profile)..startedAt = t0;
    tr.applyBackfill(120, 0);
    expect(tr.distanceM, closeTo(150, 0.01));
    expect(tr.backfilledSteps, greaterThan(150));
  });
}
