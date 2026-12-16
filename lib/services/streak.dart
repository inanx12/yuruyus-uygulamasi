import 'package:flutter/foundation.dart';

/// Günlük hedefin türü.
enum StreakGoalType {
  /// Yalnızca Patika ile kaydedilen mesafe.
  distance,

  /// Yalnızca Health Connect'ten gelen günlük adım.
  steps,

  /// Hangisi önce tamamlanırsa.
  either,
}

/// Bir günün seri kaydı.
enum DayMark {
  /// Hedef tamamlandı.
  done,

  /// Hedef kaçırıldı ama seri kalkanı zinciri korudu.
  shield,

  /// Hedef kaçırıldı, seri bitti.
  missed,
}

/// Bir günün ölçümleri.
@immutable
class DayProgress {
  const DayProgress({required this.km, this.steps});

  final double km;

  /// Bilinmiyorsa (Health Connect bağlı değil) null.
  final int? steps;
}

/// Hedef: o günkü mesafe / adım bununla karşılaştırılır.
@immutable
class StreakGoal {
  const StreakGoal({required this.type, required this.km, required this.steps});

  final StreakGoalType type;
  final double km;
  final int steps;

  bool get usesDistance => type != StreakGoalType.steps;
  bool get usesSteps => type != StreakGoalType.distance;

  bool isMet(DayProgress p) {
    final kmOk = usesDistance && p.km >= km;
    final stepsOk = usesSteps && p.steps != null && p.steps! >= steps;
    return kmOk || stepsOk;
  }
}

/// Seri defteri: kalıcı olarak saklanan ve günden güne ilerleyen durum.
///
/// Tamamlanan günler o anki hedefle "mühürlenir": hedefi sonradan
/// değiştirmek geçmişi bozmaz.
class StreakLedger {
  StreakLedger({
    Map<String, DayMark>? days,
    this.streak = 0,
    this.shields = 0,
    this.towardShield = 0,
    this.settledThrough,
  }) : days = days ?? {};

  /// Kalkan kazanmak için art arda tamamlanması gereken gün sayısı.
  static const daysPerShield = 7;

  /// En fazla biriktirilebilecek kalkan.
  static const maxShields = 3;

  /// Gün anahtarı (yyyy-MM-dd) → işaret.
  final Map<String, DayMark> days;

  /// Mevcut zincirdeki tamamlanmış gün sayısı (kalkan günleri saymaz).
  int streak;

  /// Biriken kalkan (0-3).
  int shields;

  /// Bir sonraki kalkana kadar toplanan tamamlanmış gün (0-6).
  int towardShield;

  /// Bu güne kadar (dahil) bütün günler kesinleşti.
  DateTime? settledThrough;

  static DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);

  static String key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime parseKey(String k) {
    final p = k.split('-').map(int.parse).toList();
    return DateTime(p[0], p[1], p[2]);
  }

  DayMark? markOf(DateTime d) => days[key(day(d))];

  bool isDone(DateTime d) => markOf(d) == DayMark.done;

  /// Bir günü tamamlandı olarak işler. Kalkan kazanıldıysa true döner.
  bool _markDone(DateTime d) {
    days[key(d)] = DayMark.done;
    streak++;
    towardShield++;
    if (towardShield >= daysPerShield) {
      towardShield = 0;
      if (shields < maxShields) {
        shields++;
        return true;
      }
    }
    return false;
  }

  /// Dünden geriye kesinleşmemiş günleri kapatır: tamamlandıysa işler,
  /// değilse kalkan kullanır, kalkan da yoksa seriyi sıfırlar.
  ///
  /// [progressOf] geçmiş bir günün ölçümlerini verir.
  void settle(
    DateTime today,
    StreakGoal goal,
    DayProgress Function(DateTime day) progressOf,
  ) {
    final t = day(today);
    final yesterday = t.subtract(const Duration(days: 1));
    var d = settledThrough == null
        ? yesterday
        : day(settledThrough!).add(const Duration(days: 1));
    // Uzun aradan sonra açılırsa sonsuz döngüye/aşırı işe girmeyelim.
    final floor = t.subtract(const Duration(days: 400));
    if (d.isBefore(floor)) d = floor;
    while (!d.isAfter(yesterday)) {
      if (!isDone(d)) {
        if (goal.isMet(progressOf(d))) {
          _markDone(d);
        } else if (shields > 0) {
          shields--;
          days[key(d)] = DayMark.shield;
        } else {
          days[key(d)] = DayMark.missed;
          streak = 0;
          towardShield = 0;
        }
      }
      d = DateTime(d.year, d.month, d.day + 1);
    }
    if (settledThrough == null || yesterday.isAfter(settledThrough!)) {
      settledThrough = yesterday;
    }
    _prune(t);
  }

  /// Bugünü değerlendirir. Bugün az önce tamamlandıysa sonucu döner.
  StreakEvent? evaluateToday(
    DateTime today,
    StreakGoal goal,
    DayProgress progress,
  ) {
    final t = day(today);
    if (isDone(t) || !goal.isMet(progress)) return null;
    final earned = _markDone(t);
    return StreakEvent(streak: streak, earnedShield: earned, shields: shields);
  }

  /// Yalnızca son ~5 haftayı sakla (gösterim için yeterli).
  void _prune(DateTime today) {
    final limit = today.subtract(const Duration(days: 40));
    days.removeWhere((k, _) => parseKey(k).isBefore(limit));
  }

  Map<String, dynamic> toJson() => {
    'days': days.map((k, v) => MapEntry(k, v.name)),
    'streak': streak,
    'shields': shields,
    'toward': towardShield,
    if (settledThrough != null) 'settled': key(settledThrough!),
  };

  factory StreakLedger.fromJson(Map<String, dynamic> j) => StreakLedger(
    days: (j['days'] as Map<String, dynamic>? ?? const {}).map(
      (k, v) => MapEntry(
        k,
        DayMark.values.firstWhere(
          (m) => m.name == v,
          orElse: () => DayMark.missed,
        ),
      ),
    ),
    streak: (j['streak'] as num?)?.toInt() ?? 0,
    shields: (j['shields'] as num?)?.toInt() ?? 0,
    towardShield: (j['toward'] as num?)?.toInt() ?? 0,
    settledThrough: j['settled'] == null
        ? null
        : parseKey(j['settled'] as String),
  );
}

/// Bugün hedef tamamlandığında oluşan olay (kutlama için).
@immutable
class StreakEvent {
  const StreakEvent({
    required this.streak,
    required this.earnedShield,
    required this.shields,
  });

  final int streak;
  final bool earnedShield;
  final int shields;
}
