import 'dart:math' as math;

import '../models/user_profile.dart';

/// Kalori hesaplama motoru.
///
/// Bilimsel temel:
/// * **Dinlenme metabolizması (RMR)**: Mifflin-St Jeor denklemi (boy, kilo,
///   yaş, cinsiyet). Klasik "1 MET = 3.5 ml/kg/dk" varsayımı yerine kişiye özel
///   dinlenme oksijen tüketimi kullanılır (Kozey ve ark., 2010 düzeltmesi).
/// * **Yürüme / düz ve yokuş yukarı**: ACSM metabolik denklemi
///   `VO2 = 0.1·S + 1.8·S·G` (S: m/dk, G: eğim oranı).
/// * **Yokuş aşağı**: ACSM denklemi negatif eğimde gerçeği yansıtmaz. Bunun
///   yerine Minetti ve ark. (2002) eğime göre yürüme maliyeti polinomunun düz
///   yola oranı ile yatay maliyet ölçeklenir (≈ %10 iniş en "ucuz" eğimdir,
///   daha dik inişte frenleme yüzünden maliyet tekrar artar).
/// * **Koşu (> 8 km/s)**: ACSM koşu denklemi `VO2 = 0.2·S + 0.9·S·G`.
/// * 1 litre O2 ≈ 5 kcal.
class CalorieCalculator {
  CalorieCalculator(this.profile);

  final UserProfile profile;

  static const double _kcalPerLiterO2 = 5.0;
  static const double _runningThresholdMPerMin = 134; // ≈ 8 km/s

  /// Günlük bazal metabolizma (kcal/gün) - Mifflin-St Jeor.
  double get bmrPerDay {
    final base =
        10 * profile.weightKg + 6.25 * profile.heightCm - 5 * profile.age;
    return profile.sex == Sex.male ? base + 5 : base - 161;
  }

  /// Kişiye özel dinlenme VO2 değeri (ml/kg/dk).
  double get restingVo2 {
    final kcalPerMin = bmrPerDay / 1440.0;
    final mlO2PerMin = kcalPerMin / _kcalPerLiterO2 * 1000.0;
    return mlO2PerMin / profile.weightKg;
  }

  /// Minetti (2002) eğim maliyet polinomu, J/(kg·m). Geçerli aralık ±0.45.
  static double minettiCost(double grade) {
    final i = grade.clamp(-0.45, 0.45);
    return 280.5 * math.pow(i, 5) -
        58.7 * math.pow(i, 4) -
        76.8 * math.pow(i, 3) +
        51.9 * math.pow(i, 2) +
        19.6 * i +
        2.5;
  }

  /// Hareketten kaynaklanan (net) oksijen tüketimi, ml/kg/dk.
  /// [speedMps]: m/s, [grade]: eğim oranı (0.05 = %5).
  static double netVo2(double speedMps, double grade) {
    if (speedMps < 0.2) return 0; // duruyor
    final s = speedMps * 60.0; // m/dk
    final g = grade.clamp(-0.4, 0.4);

    if (s > _runningThresholdMPerMin) {
      final horizontal = 0.2 * s;
      if (g >= 0) return horizontal + 0.9 * s * g;
      return horizontal * _downhillRatio(g);
    }

    final horizontal = 0.1 * s;
    if (g >= 0) return horizontal + 1.8 * s * g;
    return horizontal * _downhillRatio(g);
  }

  static double _downhillRatio(double grade) {
    final ratio = minettiCost(grade) / minettiCost(0);
    return ratio.clamp(0.35, 2.0);
  }

  /// [seconds] saniye boyunca harcanan TOPLAM kalori (dinlenme + hareket).
  double totalKcal(double speedMps, double grade, double seconds) {
    final vo2 = restingVo2 + netVo2(speedMps, grade);
    return _vo2ToKcal(vo2, seconds);
  }

  /// [seconds] saniye boyunca yalnızca hareketten gelen (aktif) kalori.
  double activeKcal(double speedMps, double grade, double seconds) {
    return _vo2ToKcal(netVo2(speedMps, grade), seconds);
  }

  double _vo2ToKcal(double vo2MlKgMin, double seconds) {
    final litersPerMin = vo2MlKgMin * profile.weightKg / 1000.0;
    return litersPerMin * _kcalPerLiterO2 * seconds / 60.0;
  }

  /// Vücut kitle indeksi.
  double get bmi {
    final m = profile.heightCm / 100.0;
    return profile.weightKg / (m * m);
  }
}
