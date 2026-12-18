import 'dart:math' as math;

import '../models/user_profile.dart';
import '../models/walk.dart';
import 'calorie_calculator.dart';

/// Bir günün 10 dakikalık dilimlerle aktivitesi (00:00–24:00, 144 dilim).
///
/// * **Adım**: Health Connect'ten (telefon, saat, Samsung Health…).
/// * **Aktif kalori (tahmini)**: adımdan, kişinin adım uzunluğu ve kilosuyla
///   ACSM düz yürüyüş denklemiyle hesaplanır. Patika yürüyüşü olan dilimde
///   yürüyüşün gerçek (hız + eğim) kalorisi daha büyükse o kullanılır; ikisi
///   toplanmaz, çünkü aynı hareketi ölçerler. Dinlenme kalorisi dahil değil.
class DayActivity {
  DayActivity({
    required this.day,
    required this.steps,
    required this.kcal,
    required this.walking,
    required this.hasSteps,
  });

  static const slotMinutes = 10;
  static const slots = 24 * 60 ~/ slotMinutes;
  static const slotsPerHour = 60 ~/ slotMinutes;

  /// Bir saatin "hareketli" sayılması için gereken adım (≈ 2-3 dk yürüyüş).
  static const activeHourSteps = 250;

  /// Ortalama yürüyüş temposu (adım/dk); adımdan süre/hız tahmini için.
  static const cadence = 100.0;

  /// Günün başı (yerel gece yarısı).
  final DateTime day;
  final List<int> steps;
  final List<double> kcal;

  /// Dilim bir Patika yürüyüşüyle çakışıyor mu?
  final List<bool> walking;

  /// Adım verisi okunabildi mi (Health Connect bağlı ve izinli)?
  final bool hasSteps;

  /// Ortalama adım uzunluğu (m): boyun %41,5'i (erkek) / %41,3'ü (kadın).
  static double strideM(UserProfile p) =>
      p.heightCm / 100 * (p.sex == Sex.male ? 0.415 : 0.413);

  factory DayActivity.build({
    required DateTime day,
    required Map<DateTime, int> buckets,
    required List<Walk> walks,
    required UserProfile profile,
    bool hasSteps = true,
  }) {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(start.year, start.month, start.day + 1);
    final steps = List<int>.filled(slots, 0);
    for (final e in buckets.entries) {
      final i = e.key.difference(start).inMinutes ~/ slotMinutes;
      if (i >= 0 && i < slots) steps[i] += e.value;
    }

    final calc = CalorieCalculator(profile);
    final stride = strideM(profile);
    final speed = stride * cadence / 60; // m/s
    final kcal = [
      for (final s in steps)
        s <= 0 ? 0.0 : calc.activeKcal(speed, 0, s / cadence * 60),
    ];

    final walking = List<bool>.filled(slots, false);
    final walkKcal = List<double>.filled(slots, 0);
    for (final w in walks) {
      final ws = w.startedAt, we = w.endedAt;
      if (!we.isAfter(start) || !ws.isBefore(end)) continue;
      final total = math.max(1, we.difference(ws).inSeconds);
      final first = math.max(0, ws.difference(start).inMinutes ~/ slotMinutes);
      final last = math.min(
        slots - 1,
        (we.difference(start).inSeconds - 1) ~/ (slotMinutes * 60),
      );
      for (var i = first; i <= last; i++) {
        final a = start.add(Duration(minutes: i * slotMinutes));
        final b = a.add(const Duration(minutes: slotMinutes));
        final from = ws.isAfter(a) ? ws : a;
        final to = we.isBefore(b) ? we : b;
        final sec = to.difference(from).inSeconds;
        if (sec <= 0) continue;
        walking[i] = true;
        walkKcal[i] += w.activeKcal * sec / total;
      }
    }
    for (var i = 0; i < slots; i++) {
      kcal[i] = math.max(kcal[i], walkKcal[i]);
    }

    return DayActivity(
      day: start,
      steps: steps,
      kcal: kcal,
      walking: walking,
      hasSteps: hasSteps,
    );
  }

  int get totalSteps => steps.fold(0, (a, b) => a + b);
  double get totalKcal => kcal.fold(0.0, (a, b) => a + b);
  bool get isEmpty => totalSteps == 0 && totalKcal < 0.5;

  List<int> get hourlySteps => [
    for (var h = 0; h < 24; h++)
      steps
          .sublist(h * slotsPerHour, (h + 1) * slotsPerHour)
          .fold(0, (a, b) => a + b),
  ];

  List<double> get hourlyKcal => [
    for (var h = 0; h < 24; h++)
      kcal
          .sublist(h * slotsPerHour, (h + 1) * slotsPerHour)
          .fold(0.0, (a, b) => a + b),
  ];

  List<bool> get hourlyWalking => [
    for (var h = 0; h < 24; h++)
      walking.sublist(h * slotsPerHour, (h + 1) * slotsPerHour).any((w) => w),
  ];

  /// Bir saatin 10 dakikalık dilimleri.
  List<int> stepsInHour(int h) =>
      steps.sublist(h * slotsPerHour, (h + 1) * slotsPerHour);
  List<double> kcalInHour(int h) =>
      kcal.sublist(h * slotsPerHour, (h + 1) * slotsPerHour);

  /// En hareketli saat (adım; adım yoksa kalori). Hiç hareket yoksa null.
  int? get peakHour {
    final s = hourlySteps, k = hourlyKcal;
    var best = -1;
    for (var h = 0; h < 24; h++) {
      if (s[h] == 0 && k[h] < 0.5) continue;
      if (best < 0 || s[h] > s[best] || (s[h] == s[best] && k[h] > k[best])) {
        best = h;
      }
    }
    return best < 0 ? null : best;
  }

  /// En az [activeHourSteps] adım atılan ya da Patika yürüyüşü olan saat sayısı.
  int get activeHours {
    final s = hourlySteps, w = hourlyWalking;
    var n = 0;
    for (var h = 0; h < 24; h++) {
      if (s[h] >= activeHourSteps || w[h]) n++;
    }
    return n;
  }

  /// Adımlardan tahmini mesafe (km).
  double distanceKm(UserProfile p) => totalSteps * strideM(p) / 1000;
}
