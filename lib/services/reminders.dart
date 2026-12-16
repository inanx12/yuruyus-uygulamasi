import '../models/walk.dart';

/// Bir hatırlatma saati. [days]: bit0 = Pazartesi … bit6 = Pazar
/// (Kotlin tarafındaki ReminderSlot ile aynı).
class ReminderSlot {
  const ReminderSlot({
    required this.hour,
    required this.minute,
    this.days = allDays,
  });

  static const allDays = 0x7F;
  static const weekdays = 0x1F;
  static const weekend = 0x60;

  /// Pazartesiden başlayarak kısa gün adları.
  static const dayLabels = ['Pt', 'Sa', 'Ça', 'Pe', 'Cu', 'Ct', 'Pz'];

  final int hour;
  final int minute;
  final int days;

  /// [weekday]: DateTime.monday (1) … DateTime.sunday (7).
  bool activeOn(int weekday) => days & (1 << (weekday - 1)) != 0;

  ReminderSlot copyWith({int? hour, int? minute, int? days}) => ReminderSlot(
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    days: days ?? this.days,
  );

  ReminderSlot toggleDay(int weekday) =>
      copyWith(days: days ^ (1 << (weekday - 1)));

  String get time =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// "Her gün", "Hafta içi", "Hafta sonu", "Pt, Ça, Cu" ya da "Hiçbir gün".
  String get daysText => switch (days & allDays) {
    allDays => 'Her gün',
    weekdays => 'Hafta içi',
    weekend => 'Hafta sonu',
    0 => 'Hiçbir gün',
    _ => [
      for (var d = 1; d <= 7; d++)
        if (activeOn(d)) dayLabels[d - 1],
    ].join(', '),
  };

  Map<String, Object> toJson() => {'h': hour, 'm': minute, 'd': days};

  static ReminderSlot? fromJson(Object? j) {
    if (j is! Map) return null;
    final h = j['h'], m = j['m'], d = j['d'];
    if (h is! num || m is! num) return null;
    return ReminderSlot(
      hour: h.toInt().clamp(0, 23),
      minute: m.toInt().clamp(0, 59),
      days: d is num ? d.toInt() & allDays : allDays,
    );
  }

  static List<ReminderSlot> listFromJson(Object? j) => [
    if (j is List)
      for (final e in j) ?fromJson(e),
  ];

  @override
  bool operator ==(Object other) =>
      other is ReminderSlot &&
      other.hour == hour &&
      other.minute == minute &&
      other.days == days;

  @override
  int get hashCode => Object.hash(hour, minute, days);
}

/// Hatırlatma metinleri için yürüyüş geçmişinden özet.
class WalkHabits {
  const WalkHabits({
    this.lastWalkDate,
    this.lastWalkEnd,
    this.weekKm = 0,
    this.avgKmh = defaultKmh,
  });

  static const defaultKmh = 4.8;

  final DateTime? lastWalkDate;
  final DateTime? lastWalkEnd;
  final double weekKm;

  /// Kişisel ortalama yürüyüş hızı (son 10 yürüyüş, km/sa).
  final double avgKmh;

  /// [walks] yeniden eskiye sıralı olmayabilir.
  factory WalkHabits.from(List<Walk> walks, DateTime now) {
    if (walks.isEmpty) return const WalkHabits();
    final sorted = List.of(walks)
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final last = sorted.first;
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = today.subtract(const Duration(days: 6));
    final weekKm =
        sorted
            .where((w) => !w.startedAt.isBefore(weekStart))
            .fold(0.0, (s, w) => s + w.distanceM) /
        1000;
    // Çok kısa yürüyüşler (birkaç yüz metre) hızı çarpıtır.
    final recent = sorted
        .where((w) => w.distanceM >= 500 && w.durationSec >= 300)
        .take(10);
    final dist = recent.fold(0.0, (s, w) => s + w.distanceM);
    final sec = recent.fold(0, (s, w) => s + w.durationSec);
    final kmh = sec > 0 ? (dist / 1000) / (sec / 3600) : defaultKmh;
    return WalkHabits(
      lastWalkDate: last.startedAt,
      lastWalkEnd: last.endedAt,
      weekKm: weekKm,
      avgKmh: kmh.clamp(3.0, 7.0).toDouble(),
    );
  }
}
