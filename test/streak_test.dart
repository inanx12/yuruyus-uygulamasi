import 'package:flutter_test/flutter_test.dart';
import 'package:patika/services/streak.dart';

void main() {
  const goal = StreakGoal(type: StreakGoalType.either, km: 5, steps: 8000);
  final day0 = DateTime(2026, 12, 1);
  DateTime d(int i) => DateTime(day0.year, day0.month, day0.day + i);

  /// Gün → ölçüm tablosu ile defteri [days] gün boyunca ilerletir.
  StreakLedger run(
    Map<int, DayProgress> data,
    int days, {
    StreakGoal g = goal,
    StreakLedger? ledger,
  }) {
    final l = ledger ?? StreakLedger(settledThrough: d(-1));
    DayProgress of(DateTime x) =>
        data[x.difference(day0).inDays] ?? const DayProgress(km: 0);
    for (var i = 0; i < days; i++) {
      l.settle(d(i), g, of);
      l.evaluateToday(d(i), g, of(d(i)));
    }
    return l;
  }

  const ok = DayProgress(km: 5.2);
  const okSteps = DayProgress(km: 0.4, steps: 9100);
  const short = DayProgress(km: 1.2, steps: 3000);

  test('hedef tamamlanan her gün seriyi 1 artırır', () {
    final l = run({0: ok, 1: okSteps, 2: ok}, 3);
    expect(l.streak, 3);
    expect(l.days.values, everyElement(DayMark.done));
  });

  test('kısa yürüyüş seriyi uzatmaz (eski sistemden farkı)', () {
    final l = run({0: ok, 1: short}, 3);
    expect(l.streak, 0);
    expect(l.markOf(d(1)), DayMark.missed);
  });

  test('bugün henüz tamamlanmadıysa seri bozulmaz', () {
    final l = run({0: ok, 1: ok}, 3); // 3. gün (bugün) boş
    expect(l.streak, 2);
    expect(l.markOf(d(2)), isNull);
  });

  test('7 gün üst üste = 1 kalkan', () {
    final data = {for (var i = 0; i < 7; i++) i: ok};
    final l = run(data, 7);
    expect(l.shields, 1);
    expect(l.towardShield, 0);
  });

  test('kalkan kaçırılan günü kurtarır ama seriyi artırmaz', () {
    final data = {for (var i = 0; i < 7; i++) i: ok, 8: ok};
    final l = run(data, 9); // 7. gün kaçtı
    expect(l.markOf(d(7)), DayMark.shield);
    expect(l.shields, 0);
    expect(l.streak, 8); // 7 + 1, kalkan günü sayılmaz
  });

  test('en fazla 3 kalkan birikir', () {
    final data = {for (var i = 0; i < 35; i++) i: ok};
    final l = run(data, 35);
    expect(l.streak, 35);
    expect(l.shields, StreakLedger.maxShields);
  });

  test('kalkan yoksa seri sıfırlanır, kalkanlar korunur', () {
    final data = {for (var i = 0; i < 7; i++) i: ok};
    final l = run(data, 10); // 7, 8, 9: 7'yi kalkan kurtarır, 8'de biter
    expect(l.markOf(d(7)), DayMark.shield);
    expect(l.markOf(d(8)), DayMark.missed);
    expect(l.streak, 0);
  });

  test('uygulama günlerce açılmasa da geçmiş doğru kapanır', () {
    final l = StreakLedger(settledThrough: d(-1));
    final data = {0: ok, 1: ok, 2: okSteps, 3: ok};
    l.settle(
      d(5),
      goal,
      (x) => data[x.difference(day0).inDays] ?? const DayProgress(km: 0),
    );
    expect(l.markOf(d(3)), DayMark.done);
    expect(l.markOf(d(4)), DayMark.missed);
    expect(l.streak, 0);
    expect(l.settledThrough, d(4));
  });

  test('hedefi büyütmek tamamlanmış günleri bozmaz', () {
    final l = run({0: ok, 1: ok}, 2);
    const harder = StreakGoal(type: StreakGoalType.distance, km: 10, steps: 0);
    l.settle(d(2), harder, (_) => const DayProgress(km: 0));
    expect(l.streak, 2);
  });

  test('hedef türü: yalnızca mesafe ise adım sayılmaz', () {
    const g = StreakGoal(type: StreakGoalType.distance, km: 5, steps: 8000);
    expect(g.isMet(okSteps), isFalse);
    expect(g.isMet(ok), isTrue);
    const s = StreakGoal(type: StreakGoalType.steps, km: 5, steps: 8000);
    expect(s.isMet(ok), isFalse);
    expect(s.isMet(okSteps), isTrue);
    expect(s.isMet(const DayProgress(km: 9)), isFalse); // adım bilinmiyor
  });

  test('bugün tamamlanınca olay bir kez üretilir', () {
    final l = StreakLedger(settledThrough: d(-1));
    expect(l.evaluateToday(d(0), goal, short), isNull);
    final e = l.evaluateToday(d(0), goal, ok);
    expect(e?.streak, 1);
    expect(l.evaluateToday(d(0), goal, ok), isNull);
  });

  test('7. gün tamamlanınca kalkan olayda bildirilir', () {
    final l = run({for (var i = 0; i < 6; i++) i: ok}, 6);
    l.settle(d(6), goal, (_) => ok);
    final e = l.evaluateToday(d(6), goal, ok);
    expect(e?.earnedShield, isTrue);
    expect(e?.shields, 1);
  });

  test('JSON gidiş-dönüş', () {
    final l = run({0: ok, 1: ok}, 3);
    final back = StreakLedger.fromJson(l.toJson());
    expect(back.streak, l.streak);
    expect(back.settledThrough, l.settledThrough);
    expect(back.days, l.days);
  });
}
