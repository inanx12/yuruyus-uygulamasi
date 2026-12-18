import 'dart:math' as math;

import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

/// Adım sütunları (Health Connect mavisi; açık/koyu temada 3:1 kontrastı geçer).
const stepsBarColor = Color(0xFF4F7CFF);

/// Kalori sütunları. Markanın turuncusu (#FF7A1A) beyaz zeminde 3:1'in altında
/// kaldığı için bir ton koyusu: iki temada da doğrulayıcıdan geçer.
const kcalBarColor = Color(0xFFF06A12);

final _num = NumberFormat.decimalPattern('tr_TR');

String formatCount(num v) => _num.format(v.round());

/// Eksen için "yuvarlak" üst sınır: 1, 2, 2.5, 5 × 10ⁿ.
double niceCeil(double v) {
  if (v <= 0) return 1;
  final p = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
  for (final m in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
    if (v <= m * p) return m * p;
  }
  return 10 * p;
}

/// 24 saatlik sütun grafiği. Bir sütuna dokununca (ya da parmağını
/// gezdirince) o saat seçilir; seçili sütunun değeri üstünde yazar.
///
/// Açılışta sütunlar soldan sağa sırayla, hafifçe taşıp yerine oturarak
/// büyür ([animationKey] değişince tekrar oynar).
class HourlyBarChart extends StatefulWidget {
  const HourlyBarChart({
    super.key,
    required this.values,
    required this.color,
    required this.onSelect,
    this.selected,
    this.walking,
    this.nowHour,
    this.animationKey,
    this.minScale = 1,
    this.height = 170,
  });

  /// Eksenin en az bu kadar olması (birkaç adımlık gün dev görünmesin).
  final double minScale;

  final List<double> values;
  final Color color;
  final int? selected;
  final ValueChanged<int> onSelect;

  /// Patika yürüyüşü olan saatler (altta 🚶 işareti).
  final List<bool>? walking;

  /// Bugünse şu anki saat; sonrası "henüz gelmedi" diye silik çizilir.
  final int? nowHour;
  final Object? animationKey;
  final double height;

  @override
  State<HourlyBarChart> createState() => _HourlyBarChartState();
}

class _HourlyBarChartState extends State<HourlyBarChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _grow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  @override
  void didUpdateWidget(HourlyBarChart old) {
    super.didUpdateWidget(old);
    if (old.animationKey != widget.animationKey) _grow.forward(from: 0);
  }

  @override
  void dispose() {
    _grow.dispose();
    super.dispose();
  }

  void _hit(Offset p, double width) {
    final i = (p.dx / (width / 24)).floor().clamp(0, 23);
    if (i != widget.selected) widget.onSelect(i);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final walking = widget.walking;
    final hasWalk = walking != null && walking.any((w) => w);
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _hit(d.localPosition, w),
          onHorizontalDragUpdate: (d) => _hit(d.localPosition, w),
          child: Semantics(
            label: 'Saatlik grafik. Bir saate dokunarak ayrıntısını gör.',
            child: AnimatedBuilder(
              animation: _grow,
              builder: (context, _) => CustomPaint(
                size: Size(
                  w,
                  _HourlyPainter.top + widget.height + 24 + (hasWalk ? 22 : 0),
                ),
                painter: _HourlyPainter(
                  values: widget.values,
                  color: widget.color,
                  selected: widget.selected,
                  walking: walking,
                  nowHour: widget.nowHour,
                  grow: _grow.value,
                  minScale: widget.minScale,
                  plotHeight: widget.height,
                  grid: t.colorScheme.outlineVariant.withValues(alpha: 0.6),
                  ink: t.colorScheme.onSurface,
                  muted: t.colorScheme.onSurfaceVariant,
                  surface: t.cardTheme.color ?? t.colorScheme.surface,
                  labelStyle: t.textTheme.labelSmall!,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HourlyPainter extends CustomPainter {
  _HourlyPainter({
    required this.values,
    required this.color,
    required this.selected,
    required this.walking,
    required this.nowHour,
    required this.grow,
    required this.minScale,
    required this.plotHeight,
    required this.grid,
    required this.ink,
    required this.muted,
    required this.surface,
    required this.labelStyle,
  });

  final List<double> values;
  final Color color;
  final int? selected;
  final List<bool>? walking;
  final int? nowHour;
  final double grow;
  final double minScale;
  final double plotHeight;
  final Color grid, ink, muted, surface;
  final TextStyle labelStyle;

  static const top = 22.0; // seçili değerin etiketi için yer

  TextPainter _text(String s, TextStyle st) => TextPainter(
    text: TextSpan(text: s, style: st),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final max = niceCeil(math.max(minScale, values.fold(0.0, math.max)));
    final base = top + plotHeight;
    final slot = w / 24;
    final bar = math.min(24.0, slot - 3);

    // Izgara: taban, yarı ve üst çizgi (ince, düz, silik); üst değer sağda.
    final gp = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final f in const [0.0, 0.5, 1.0]) {
      final y = base - plotHeight * f;
      canvas.drawLine(Offset(0, y), Offset(w, y), gp);
      if (f > 0) {
        final tp = _text(
          formatCount(max * f),
          labelStyle.copyWith(color: muted, fontSize: 10),
        );
        // Etiketin altındaki çizgiyi kes ki üst üste binmesin.
        canvas.drawRect(
          Rect.fromLTWH(
            w - tp.width - 6,
            y - tp.height / 2,
            tp.width + 6,
            tp.height,
          ),
          Paint()..color = surface,
        );
        tp.paint(canvas, Offset(w - tp.width, y - tp.height / 2));
      }
    }

    // Sütunlar.
    for (var i = 0; i < 24; i++) {
      final v = values[i];
      if (v <= 0) continue;
      final start = i * 0.022;
      final local = ((grow - start) / 0.55).clamp(0.0, 1.0);
      final k = Curves.easeOutBack.transform(local);
      final h = math.max(2.0, plotHeight * v / max) * k;
      if (h <= 0) continue;
      final x = i * slot + (slot - bar) / 2;
      final future = nowHour != null && i > nowHour!;
      final dim = selected != null && selected != i;
      final c = future
          ? color.withValues(alpha: 0.2)
          : dim
          ? color.withValues(alpha: 0.42)
          : color;
      final r = math.min(4.0, bar / 2);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(x, base - h, bar, h),
          topLeft: Radius.circular(r),
          topRight: Radius.circular(r),
        ),
        Paint()..color = c,
      );
    }

    // Seçili saatin değeri sütunun üstünde (yalnızca o).
    final sel = selected;
    if (sel != null && grow > 0.6) {
      final v = values[sel];
      final h = v <= 0 ? 0.0 : math.max(2.0, plotHeight * v / max);
      final tp = _text(
        formatCount(v),
        labelStyle.copyWith(color: ink, fontWeight: FontWeight.w800),
      );
      final cx = (sel + 0.5) * slot;
      final x = (cx - tp.width / 2).clamp(0.0, w - tp.width);
      tp.paint(canvas, Offset(x, base - h - tp.height - 4));
    }

    // Saat etiketleri: 00 06 12 18 24 (sınırlarda).
    for (final hr in const [0, 6, 12, 18, 24]) {
      final tp = _text(
        hr.toString().padLeft(2, '0'),
        labelStyle.copyWith(color: muted),
      );
      final x = (hr * slot - tp.width / 2).clamp(0.0, w - tp.width);
      tp.paint(canvas, Offset(x, base + 6));
    }

    // Patika yürüyüşleri: renk değil şekil (renk körlüğünde de okunur).
    final wk = walking;
    if (wk != null) {
      final icon = Icons.directions_walk_rounded;
      for (var i = 0; i < 24; i++) {
        if (!wk[i]) continue;
        final tp = TextPainter(
          text: TextSpan(
            text: String.fromCharCode(icon.codePoint),
            style: TextStyle(
              fontFamily: icon.fontFamily,
              package: icon.fontPackage,
              fontSize: 13,
              color: muted,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset((i + 0.5) * slot - tp.width / 2, base + 26));
      }
    }
  }

  @override
  bool shouldRepaint(_HourlyPainter o) =>
      o.grow != grow ||
      o.selected != selected ||
      o.values != values ||
      o.color != color ||
      o.walking != walking ||
      o.nowHour != nowHour ||
      o.grid != grid;
}

/// Seçili saatin 10 dakikalık dilimleri: 6 sütun, her birinin değeri
/// üstünde (ayrıntının "tablo" görünümü).
class SlotBars extends StatelessWidget {
  const SlotBars({
    super.key,
    required this.values,
    required this.color,
    required this.hour,
    this.height = 96,
  });

  final List<double> values;
  final Color color;
  final int hour;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final max = niceCeil(values.fold(0.0, math.max));
    return SizedBox(
      height: height + 40,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    values[i] <= 0 ? '–' : formatCount(values[i]),
                    style: t.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: values[i] <= 0
                          ? t.colorScheme.onSurfaceVariant
                          : t.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  TweenAnimationBuilder<double>(
                    key: ValueKey('$hour-$i'),
                    tween: Tween(begin: 0, end: values[i] / max),
                    duration: Duration(milliseconds: 420 + i * 60),
                    curve: Curves.easeOutBack,
                    builder: (context, f, _) => Container(
                      width: 24,
                      height: math.max(0, height * f),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  Container(height: 1, color: t.colorScheme.outlineVariant),
                  const SizedBox(height: 4),
                  Text(
                    '${hour.toString().padLeft(2, '0')}:${(i * 10).toString().padLeft(2, '0')}',
                    style: t.textTheme.labelSmall?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Ana sayfadaki adım kartı için küçük, etiketsiz 24 saat grafiği.
class MiniHourlyBars extends StatelessWidget {
  const MiniHourlyBars({
    super.key,
    required this.values,
    required this.color,
    this.nowHour,
    this.height = 36,
  });

  final List<double> values;
  final Color color;
  final int? nowHour;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return CustomPaint(
      size: Size(double.infinity, height + 1),
      painter: _MiniPainter(
        values,
        color,
        nowHour,
        t.colorScheme.outlineVariant.withValues(alpha: 0.6),
      ),
    );
  }
}

class _MiniPainter extends CustomPainter {
  _MiniPainter(this.values, this.color, this.nowHour, this.grid);
  final List<double> values;
  final Color color;
  final int? nowHour;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height - 1;
    final slot = size.width / 24;
    final bar = math.min(10.0, slot - 3);
    final max = values.fold(0.0, math.max);
    canvas.drawLine(
      Offset(0, h + 0.5),
      Offset(size.width, h + 0.5),
      Paint()
        ..color = grid
        ..strokeWidth = 1,
    );
    if (max <= 0) return;
    for (var i = 0; i < 24; i++) {
      if (values[i] <= 0) continue;
      final bh = math.max(2.0, h * values[i] / max);
      final x = i * slot + (slot - bar) / 2;
      final c = nowHour == i ? color : color.withValues(alpha: 0.55);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(x, h - bh, bar, bh),
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        ),
        Paint()..color = c,
      );
    }
  }

  @override
  bool shouldRepaint(_MiniPainter o) =>
      o.values != values || o.color != color || o.nowHour != nowHour;
}
