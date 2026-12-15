import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/walk.dart';
import '../theme.dart';
import '../utils/format.dart';

/// Gradyanlı dairesel ilerleme halkası.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.progress,
    required this.size,
    this.stroke = 14,
    this.child,
  });

  final double progress;
  final double size;
  final double stroke;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final track = Theme.of(context).colorScheme.surfaceContainerHighest;
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: progress.clamp(0, 1)),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => CustomPaint(
          painter: _RingPainter(v, stroke, track),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress, this.stroke, this.track);
  final double progress;
  final double stroke;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    canvas.drawArc(
      r,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (progress <= 0) return;
    final paint = Paint()
      ..shader = const SweepGradient(
        colors: [AppColors.green, AppColors.lime, AppColors.green],
        transform: GradientRotation(-math.pi / 2),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * progress, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.track != track;
}

/// Bir metriği gösteren kart.
class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.icon,
    required this.color,
    required this.value,
    required this.unit,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String unit;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: value,
                      style: t.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    TextSpan(
                      text: ' $unit',
                      style: t.textTheme.bodySmall?.copyWith(
                        color: t.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: t.textTheme.labelMedium?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Yokuş yukarı / düz / yokuş aşağı dağılım çubuğu.
class TerrainBar extends StatelessWidget {
  const TerrainBar({
    super.key,
    required this.uphillM,
    required this.flatM,
    required this.downhillM,
  });

  final double uphillM, flatM, downhillM;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final total = uphillM + flatM + downhillM;
    final parts = [
      (
        Terrain.uphill,
        uphillM,
        AppColors.uphill,
        'Yokuş yukarı',
        Icons.trending_up_rounded,
      ),
      (Terrain.flat, flatM, AppColors.flat, 'Düz', Icons.trending_flat_rounded),
      (
        Terrain.downhill,
        downhillM,
        AppColors.downhill,
        'Yokuş aşağı',
        Icons.trending_down_rounded,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 14,
            child: total <= 0
                ? Container(color: t.colorScheme.surfaceContainerHighest)
                : Row(
                    children: [
                      for (final p in parts)
                        if (p.$2 > 0)
                          Expanded(
                            flex: math.max(1, (p.$2 / total * 1000).round()),
                            child: Container(color: p.$3),
                          ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final p in parts)
              Expanded(
                child: Row(
                  children: [
                    Icon(p.$5, size: 18, color: p.$3),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.$4,
                            overflow: TextOverflow.ellipsis,
                            style: t.textTheme.labelSmall?.copyWith(
                              color: t.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            total <= 0
                                ? '-'
                                : '${formatKm(p.$2)} km · %${(p.$2 / total * 100).round()}',
                            style: t.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Eğim rozeti: "↗ +6% Yokuş yukarı"
class GradeBadge extends StatelessWidget {
  const GradeBadge({super.key, required this.grade});
  final double grade;

  @override
  Widget build(BuildContext context) {
    final terrain = terrainOf(grade);
    final (color, icon, label) = switch (terrain) {
      Terrain.uphill => (
        AppColors.uphill,
        Icons.trending_up_rounded,
        'Yokuş yukarı',
      ),
      Terrain.downhill => (
        AppColors.downhill,
        Icons.trending_down_rounded,
        'Yokuş aşağı',
      ),
      Terrain.flat => (AppColors.flat, Icons.trending_flat_rounded, 'Düz yol'),
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(40),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 6),
          Text(
            '$label  ${formatGrade(grade)}',
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Mesafeye göre yükseklik profili; çizgi eğime göre renklenir.
class ElevationChart extends StatelessWidget {
  const ElevationChart({super.key, required this.points, this.height = 140});
  final List<TrackPoint> points;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    if (points.length < 2) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            'Yükseklik verisi için biraz daha yürü 🙂',
            style: TextStyle(color: t.colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _ElevationPainter(
          points,
          t.colorScheme.onSurfaceVariant,
          t.colorScheme.outlineVariant,
        ),
      ),
    );
  }
}

class _ElevationPainter extends CustomPainter {
  _ElevationPainter(this.points, this.labelColor, this.gridColor);
  final List<TrackPoint> points;
  final Color labelColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 38.0, bottomPad = 18.0;
    final w = size.width - leftPad;
    final h = size.height - bottomPad;
    var minA = points.map((p) => p.altitude).reduce(math.min);
    var maxA = points.map((p) => p.altitude).reduce(math.max);
    if (maxA - minA < 10) {
      final mid = (maxA + minA) / 2;
      minA = mid - 5;
      maxA = mid + 5;
    }
    final maxD = math.max(points.last.distance, 1.0);

    Offset at(TrackPoint p) => Offset(
      leftPad + p.distance / maxD * w,
      h - (p.altitude - minA) / (maxA - minA) * (h - 8) - 4,
    );

    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (var i = 0; i <= 2; i++) {
      final y = 4 + (h - 8) * i / 2;
      canvas.drawLine(Offset(leftPad, y), Offset(size.width, y), grid);
      final alt = maxA - (maxA - minA) * i / 2;
      tp.text = TextSpan(
        text: '${alt.round()} m',
        style: TextStyle(color: labelColor, fontSize: 10),
      );
      tp.layout();
      tp.paint(canvas, Offset(0, y - tp.height / 2));
    }
    tp.text = TextSpan(
      text: '${formatKm(maxD)} km',
      style: TextStyle(color: labelColor, fontSize: 10),
    );
    tp.layout();
    tp.paint(canvas, Offset(size.width - tp.width, h + 4));
    tp.text = TextSpan(
      text: '0',
      style: TextStyle(color: labelColor, fontSize: 10),
    );
    tp.layout();
    tp.paint(canvas, Offset(leftPad, h + 4));

    // Dolgu
    final fill = Path()..moveTo(leftPad, h);
    for (final p in points) {
      fill.lineTo(at(p).dx, at(p).dy);
    }
    fill
      ..lineTo(leftPad + w, h)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.green.withValues(alpha: 0.35),
            AppColors.green.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(leftPad, 0, w, h)),
    );

    // Eğime göre renkli çizgi
    final line = Paint()
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (var i = 1; i < points.length; i++) {
      line.color = colorForGrade(points[i].grade);
      canvas.drawLine(at(points[i - 1]), at(points[i]), line);
    }
  }

  @override
  bool shouldRepaint(_ElevationPainter old) =>
      old.points.length != points.length || old.labelColor != labelColor;
}

Color colorForGrade(double grade) => switch (terrainOf(grade)) {
  Terrain.uphill => AppColors.uphill,
  Terrain.downhill => AppColors.downhill,
  Terrain.flat => AppColors.flat,
};

/// Son 7 günün km çubuk grafiği.
class WeeklyBars extends StatelessWidget {
  const WeeklyBars({super.key, required this.values, required this.goalKm});
  final List<double> values;
  final double goalKm;

  static const _days = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final maxV = math.max(values.fold(0.0, math.max), goalKm);
    final today = DateTime.now();
    return SizedBox(
      height: 130,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (values[i] > 0)
                    Text(
                      formatNum(values[i]),
                      style: t.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  const SizedBox(height: 4),
                  TweenAnimationBuilder<double>(
                    tween: Tween(
                      begin: 0,
                      end: maxV <= 0 ? 0 : values[i] / maxV,
                    ),
                    duration: Duration(milliseconds: 500 + i * 80),
                    curve: Curves.easeOutBack,
                    builder: (_, v, _) => Container(
                      width: 22,
                      height: math.max(6, 80 * v),
                      decoration: BoxDecoration(
                        gradient: values[i] >= goalKm && goalKm > 0
                            ? AppColors.brandGradient
                            : null,
                        color: values[i] >= goalKm && goalKm > 0
                            ? null
                            : values[i] > 0
                            ? AppColors.green.withValues(alpha: 0.55)
                            : t.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _days[today.subtract(Duration(days: 6 - i)).weekday - 1],
                    style: t.textTheme.labelSmall?.copyWith(
                      color: i == 6
                          ? t.colorScheme.primary
                          : t.colorScheme.onSurfaceVariant,
                      fontWeight: i == 6 ? FontWeight.w800 : FontWeight.w500,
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

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
