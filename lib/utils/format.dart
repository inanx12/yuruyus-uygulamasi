import 'dart:math' as math;

String formatDuration(int totalSec) {
  final h = totalSec ~/ 3600;
  final m = (totalSec % 3600) ~/ 60;
  final s = totalSec % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

String formatDurationShort(int totalSec) {
  final h = totalSec ~/ 3600;
  final m = (totalSec % 3600) ~/ 60;
  if (h > 0) return '$h sa $m dk';
  if (m > 0) return '$m dk';
  return '$totalSec sn';
}

String formatKm(double meters, {int digits = 2}) =>
    (meters / 1000).toStringAsFixed(digits).replaceAll('.', ',');

String formatNum(double v, {int digits = 1}) =>
    v.toStringAsFixed(digits).replaceAll('.', ',');

/// Tempo: dk:sn / km
String formatPace(double minPerKm) {
  if (minPerKm <= 0 || minPerKm.isInfinite || minPerKm > 60) return '--:--';
  final m = minPerKm.floor();
  final s = ((minPerKm - m) * 60).round();
  return '$m:${s.toString().padLeft(2, '0')}';
}

String formatGrade(double grade) {
  final p = (grade * 100).round();
  return '${p > 0 ? '+' : ''}$p%';
}

const _motivation = [
  'Her adım bir önceki halinden daha güçlü bir sen demek. 💪',
  'Bugün yürüdüğün yol, yarın koşacağın yolun hazırlığı.',
  'Yavaş gitmek sorun değil, durmak sorun. Hadi! 🚶',
  'Kafanı boşalt, kulaklığı tak, rotayı sen çiz. 🎧',
  'Yokuşlar seni yormaz; seni yokuşa hazırlar. ⛰️',
  'En iyi yürüyüş, başladığın yürüyüştür.',
  'Bir simit kadar kalori yakmak 4 km uzağında. 🥯',
  'Seri kırılmasın! Bugün de birkaç bin adım at. 🔥',
  'Telefonu cebine koy, hedefe sen yürü. Ölçmesi benden.',
  'Temiz hava + biraz ter = günün en iyi yatırımı. 📈',
];

String motivationOfTheDay() {
  final now = DateTime.now();
  final dayIndex = now.year * 400 + now.month * 31 + now.day;
  return _motivation[dayIndex % _motivation.length];
}

/// Yakılan kaloriyi eğlenceli bir karşılığa çevirir.
String funEquivalent(double kcal) {
  final options = <(String, double)>[
    ('🥯 simit', 300),
    ('🍫 çikolata', 230),
    ('🍕 dilim pizza', 285),
    ('🍌 muz', 105),
    ('🍯 dilim baklava', 165),
  ];
  final pick = options[(kcal.round()) % options.length];
  final count = kcal / pick.$2;
  if (count < 0.3) return 'Isınma turu tamam! Bir dahakine biraz daha uzun? 😉';
  final shown = count >= 2 ? count.round().toString() : formatNum(count);
  return '≈ $shown ${pick.$1} yaktın!';
}

String greeting() {
  final h = DateTime.now().hour;
  if (h < 6) return 'İyi geceler';
  if (h < 12) return 'Günaydın';
  if (h < 18) return 'İyi günler';
  return 'İyi akşamlar';
}

double niceMax(double v) {
  if (v <= 0) return 1;
  final mag = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
  for (final f in [1, 2, 2.5, 5, 10]) {
    if (v <= f * mag) return f * mag;
  }
  return 10 * mag;
}
