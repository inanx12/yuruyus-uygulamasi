import 'package:flutter_test/flutter_test.dart';
import 'package:patika/models/user_profile.dart';
import 'package:patika/services/calorie_calculator.dart';

void main() {
  const profile = UserProfile(
    name: 'Test',
    sex: Sex.male,
    age: 21,
    heightCm: 178,
    weightKg: 75,
  );
  final calc = CalorieCalculator(profile);

  test('Mifflin-St Jeor BMR', () {
    // 10*75 + 6.25*178 - 5*21 + 5 = 1762.5
    expect(calc.bmrPerDay, closeTo(1762.5, 0.01));
  });

  test('dinlenme VO2 ~3.5 ml/kg/dk civarında', () {
    expect(calc.restingVo2, inInclusiveRange(2.8, 3.8));
  });

  test('5 km/s düz yürüyüş saatte ~250-350 kcal (75 kg)', () {
    final kcal = calc.totalKcal(5 / 3.6, 0, 3600);
    expect(kcal, inInclusiveRange(250, 350));
  });

  test('yokuş yukarı > düz > hafif yokuş aşağı', () {
    final up = calc.totalKcal(5 / 3.6, 0.08, 3600);
    final flat = calc.totalKcal(5 / 3.6, 0, 3600);
    final down = calc.totalKcal(5 / 3.6, -0.08, 3600);
    expect(up, greaterThan(flat * 1.6));
    expect(down, lessThan(flat));
  });

  test('çok dik iniş, hafif inişten daha maliyetli (Minetti)', () {
    expect(
      CalorieCalculator.netVo2(1.2, -0.30),
      greaterThan(CalorieCalculator.netVo2(1.2, -0.10)),
    );
  });

  test('dururken aktif kalori sıfır', () {
    expect(calc.activeKcal(0, 0.1, 60), 0);
    expect(calc.totalKcal(0, 0, 60), greaterThan(0));
  });

  test('daha hızlı = daha fazla kalori', () {
    expect(
      calc.totalKcal(1.8, 0, 600),
      greaterThan(calc.totalKcal(1.2, 0, 600)),
    );
  });
}
