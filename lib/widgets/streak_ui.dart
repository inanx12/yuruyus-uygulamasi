import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../services/native_bridge.dart';
import '../services/streak.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'detection_ui.dart';

const shieldColor = Color(0xFF38BDF8);
const _flameGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFFFFB020), Color(0xFFFF5A1F)],
);

final _num = NumberFormat.decimalPattern('tr_TR');
const _dayNames = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

/// Bugünkü hedefe ilerleme (0-1): mesafe ve adımdan hangisi öndeyse.
double todayFraction(AppState s) {
  final g = s.goal;
  final p = s.todayProgress;
  var f = 0.0;
  if (g.usesDistance && g.km > 0) f = math.max(f, p.km / g.km);
  if (g.usesSteps && p.steps != null && g.steps > 0) {
    f = math.max(f, p.steps! / g.steps);
  }
  return f.clamp(0.0, 1.0);
}

// ----------------------------------------------------------------------
// Ana sayfa: seri kartı
// ----------------------------------------------------------------------

class StreakCard extends StatelessWidget {
  const StreakCard({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = AppScope.of(context);
    final l = s.ledger;
    final done = s.todayDone;
    final streak = l.streak;

    final String status;
    if (done) {
      status = 'Bugün tamam ✓ Yarın görüşürüz';
    } else if (s.remainingText.isEmpty) {
      status = 'Bugünkü hedefini tamamla';
    } else if (streak > 0) {
      status = 'Sürdürmek için ${s.remainingText}';
    } else {
      status = 'Başlatmak için ${s.remainingText}';
    }

    final toNext = StreakLedger.daysPerShield - l.towardShield;
    final shieldNote = l.shields >= StreakLedger.maxShields
        ? 'Kalkanların dolu'
        : 'yenisine $toNext gün (7 gün üst üste = 1 kalkan)';

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _Flame(lit: done, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '$streak',
                              style: t.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w900,
                                color: streak > 0 ? AppColors.kcal : null,
                              ),
                            ),
                            TextSpan(
                              text: ' günlük seri',
                              style: t.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        status,
                        style: t.textTheme.bodySmall?.copyWith(
                          color: done
                              ? AppColors.green
                              : t.colorScheme.onSurfaceVariant,
                          fontWeight: done ? FontWeight.w700 : null,
                        ),
                      ),
                    ],
                  ),
                ),
                ShieldRow(count: l.shields),
              ],
            ),
            const SizedBox(height: 14),
            _WeekStrip(fraction: todayFraction(s)),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.shield_rounded, size: 14, color: shieldColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Kalkan ${l.shields}/${StreakLedger.maxShields} · $shieldNote',
                    style: t.textTheme.labelSmall?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 3 kalkan simgesi; dolu olanlar renkli.
class ShieldRow extends StatelessWidget {
  const ShieldRow({super.key, required this.count, this.size = 18});
  final int count;
  final double size;

  @override
  Widget build(BuildContext context) {
    final off = Theme.of(context).colorScheme.outlineVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < StreakLedger.maxShields; i++)
          Icon(
            i < count ? Icons.shield_rounded : Icons.shield_outlined,
            size: size,
            color: i < count ? shieldColor : off,
          ),
      ],
    );
  }
}

class _Flame extends StatelessWidget {
  const _Flame({required this.lit, this.size = 40});
  final bool lit;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: lit ? _flameGradient : null,
        color: lit ? null : AppColors.kcal.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
        boxShadow: lit
            ? [
                BoxShadow(
                  color: AppColors.kcal.withValues(alpha: 0.35),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Icon(
        Icons.local_fire_department_rounded,
        size: size * 0.62,
        color: lit ? Colors.white : AppColors.kcal.withValues(alpha: 0.6),
        shadows: lit ? null : [Shadow(color: t.colorScheme.surface)],
      ),
    );
  }
}

/// Bu haftanın günleri (Pzt-Paz): 🔥 tamam, 🛡️ kalkan, ✕ kaçtı, bugün halka.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.fraction});
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = AppScope.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < 7; i++)
          () {
            final d = DateTime(monday.year, monday.month, monday.day + i);
            final isToday = d == today;
            final mark = s.ledger.markOf(d);
            final future = d.isAfter(today);
            Widget dot;
            if (mark == DayMark.done) {
              dot = Container(
                decoration: const BoxDecoration(
                  gradient: _flameGradient,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.local_fire_department_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              );
            } else if (mark == DayMark.shield) {
              dot = Container(
                decoration: BoxDecoration(
                  color: shieldColor.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.shield_rounded,
                  color: shieldColor,
                  size: 17,
                ),
              );
            } else if (isToday) {
              dot = Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: fraction,
                    strokeWidth: 3.5,
                    color: AppColors.kcal,
                    backgroundColor: t.colorScheme.surfaceContainerHighest,
                    strokeCap: StrokeCap.round,
                  ),
                  Center(
                    child: Text(
                      '${(fraction * 100).round()}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: t.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              );
            } else if (mark == DayMark.missed) {
              dot = Container(
                decoration: BoxDecoration(
                  color: t.colorScheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: t.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                ),
              );
            } else {
              dot = Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: t.colorScheme.outlineVariant,
                    width: future ? 1 : 1.5,
                  ),
                ),
              );
            }
            return Column(
              children: [
                SizedBox(width: 32, height: 32, child: dot),
                const SizedBox(height: 4),
                Text(
                  _dayNames[i],
                  style: t.textTheme.labelSmall?.copyWith(
                    fontWeight: isToday ? FontWeight.w900 : FontWeight.w500,
                    color: isToday
                        ? AppColors.kcal
                        : t.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            );
          }(),
      ],
    );
  }
}

// ----------------------------------------------------------------------
// Kutlama
// ----------------------------------------------------------------------

/// Bekleyen kutlama varsa gösterir (özet ekranı ve ana sayfa çağırır).
Future<void> maybeCelebrate(BuildContext context) async {
  final e = AppScope.read(context).takeCelebration();
  if (e == null || !context.mounted) return;
  HapticFeedback.heavyImpact();
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Kapat',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (_, _, _) => _Celebration(event: e),
    transitionBuilder: (_, a, _, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(
        scale: Tween(
          begin: 0.9,
          end: 1.0,
        ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
        child: child,
      ),
    ),
  );
}

class _Celebration extends StatefulWidget {
  const _Celebration({required this.event});
  final StreakEvent event;

  @override
  State<_Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<_Celebration>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final e = widget.event;
    final title = e.streak == 1 ? 'Seri başladı!' : '${e.streak} günlük seri!';
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, _) =>
                  CustomPaint(painter: _ConfettiPainter(_c.value)),
            ),
          ),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Material(
              color: t.colorScheme.surface,
              borderRadius: BorderRadius.circular(28),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.3, end: 1),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.elasticOut,
                      builder: (_, v, child) =>
                          Transform.scale(scale: v, child: child),
                      child: const _Flame(lit: true, size: 96),
                    ),
                    const SizedBox(height: 18),
                    TweenAnimationBuilder<double>(
                      tween: Tween(
                        begin: math.max(0, e.streak - 1).toDouble(),
                        end: e.streak.toDouble(),
                      ),
                      duration: const Duration(milliseconds: 700),
                      builder: (_, v, _) => Text(
                        '${v.round()}',
                        style: t.textTheme.displayMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: AppColors.kcal,
                          height: 1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: t.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Bugünün hedefi tamam 🎯 Zincir yarına aktarıldı.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: t.colorScheme.onSurfaceVariant),
                    ),
                    if (e.earnedShield) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: shieldColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.shield_rounded,
                              color: shieldColor,
                              size: 28,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Yeni kalkan kazandın!',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    'Bir günü kaçırırsan serini o korur.',
                                    style: t.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            ShieldRow(count: e.shields),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    GradientButton(
                      icon: Icons.check_rounded,
                      label: 'Süper!',
                      onTap: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Yukarıdan dökülen renkli konfeti (rastgele ama her seferinde aynı desen).
class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t);
  final double t;

  static const _colors = [
    Color(0xFFFFB020),
    Color(0xFFFF5A1F),
    AppColors.lime,
    AppColors.green,
    shieldColor,
    Color(0xFFA78BFA),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(7);
    final paint = Paint();
    for (var i = 0; i < 70; i++) {
      final x0 = r.nextDouble() * size.width;
      final delay = r.nextDouble() * 0.35;
      final speed = 0.7 + r.nextDouble() * 0.6;
      final p = ((t - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (p <= 0) continue;
      final y = -20 + p * speed * (size.height + 40);
      final x = x0 + math.sin(p * 6 + i) * 24;
      final opacity = p > 0.8 ? (1 - p) / 0.2 : 1.0;
      paint.color = _colors[i % _colors.length].withValues(alpha: opacity);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p * 8 + i);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-4, -2.5, 8, 5),
          const Radius.circular(1.5),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

// ----------------------------------------------------------------------
// Profil: seri ayarları
// ----------------------------------------------------------------------

class StreakSettingsCard extends StatelessWidget {
  const StreakSettingsCard({super.key});

  Future<void> _toggleReminder(BuildContext context, bool v) async {
    final s = AppScope.read(context);
    if (v) {
      final err = await NativeBridge.instance.requestNotificationPermission();
      if (err != null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err), behavior: SnackBarBehavior.floating),
          );
        }
        return;
      }
    }
    await s.setStreakReminder(v);
  }

  Future<void> _pickTime(BuildContext context) async {
    final s = AppScope.read(context);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: s.reminderHour, minute: s.reminderMinute),
      helpText: 'Hatırlatma saati',
    );
    if (picked != null) await s.setReminderTime(picked.hour, picked.minute);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = AppScope.of(context);
    final divider = Divider(height: 1, color: t.colorScheme.outlineVariant);
    final km = s.profile?.dailyGoalKm ?? 5;
    final time =
        '${s.reminderHour.toString().padLeft(2, '0')}:'
        '${s.reminderMinute.toString().padLeft(2, '0')}';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SmartToggle(
            icon: Icons.local_fire_department_rounded,
            color: AppColors.kcal,
            title: 'Seri',
            subtitle:
                'Günlük hedefini tamamladıkça zincir uzar. Kapatınca yalnızca '
                'gizlenir; ilerlemen silinmez.',
            value: s.streakEnabled,
            onChanged: s.setStreakEnabled,
          ),
          if (s.streakEnabled) ...[
            divider,
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Gün ne zaman tamamlanır?',
                    style: t.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<StreakGoalType>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: StreakGoalType.distance,
                          label: Text('Mesafe'),
                        ),
                        ButtonSegment(
                          value: StreakGoalType.steps,
                          label: Text('Adım'),
                        ),
                        ButtonSegment(
                          value: StreakGoalType.either,
                          label: Text('Biri yeter'),
                        ),
                      ],
                      selected: {s.goalType},
                      onSelectionChanged: (v) => s.setGoalType(v.first),
                    ),
                  ),
                  if (s.goal.usesDistance)
                    _Stepper(
                      icon: Icons.route_rounded,
                      color: AppColors.distance,
                      label: 'Günlük mesafe',
                      value:
                          '${km.toStringAsFixed(km % 1 == 0 ? 0 : 1).replaceAll('.', ',')} km',
                      onMinus: km > 1 ? () => s.setDailyGoalKm(km - 0.5) : null,
                      onPlus: km < 30 ? () => s.setDailyGoalKm(km + 0.5) : null,
                    ),
                  if (s.goal.usesSteps)
                    _Stepper(
                      icon: Icons.directions_walk_rounded,
                      color: shieldColor,
                      label: 'Günlük adım',
                      value: _num.format(s.dailyStepGoal),
                      onMinus: s.dailyStepGoal > 2000
                          ? () => s.setDailyStepGoal(s.dailyStepGoal - 500)
                          : null,
                      onPlus: s.dailyStepGoal < 30000
                          ? () => s.setDailyStepGoal(s.dailyStepGoal + 500)
                          : null,
                    ),
                  if (s.goal.usesSteps && !s.stepsAvailable)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 6),
                      child: Text(
                        'Adımlar Health Connect\'ten gelir; aşağıdaki '
                        'Bağlantılar\'dan bağlayınca sayılmaya başlar.',
                        style: t.textTheme.bodySmall?.copyWith(
                          color: AppColors.kcal,
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.shield_rounded,
                        color: shieldColor,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Seri kalkanı: 7 gün üst üste tamamla, 1 kalkan '
                          'kazan (en fazla 3). Kaçırdığın gün otomatik '
                          'kullanılır.',
                          style: t.textTheme.bodySmall?.copyWith(
                            color: t.colorScheme.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
            divider,
            SmartToggle(
              icon: Icons.notifications_active_rounded,
              color: const Color(0xFFA78BFA),
              title: 'Akşam hatırlatması',
              subtitle:
                  'Hedefin tamamlanmadıysa saat $time\'da haber veririm. '
                  'Tamamladıysan hiç rahatsız etmem.',
              value: s.streakReminder,
              onChanged: (v) => _toggleReminder(context, v),
            ),
            if (s.streakReminder)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => _pickTime(context),
                    icon: const Icon(Icons.schedule_rounded, size: 18),
                    label: Text('Saat: $time'),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.onMinus,
    required this.onPlus,
  });
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: t.textTheme.bodyMedium)),
          IconButton.filledTonal(
            onPressed: onMinus,
            icon: const Icon(Icons.remove_rounded, size: 18),
            visualDensity: VisualDensity.compact,
          ),
          SizedBox(
            width: 76,
            child: Text(
              value,
              textAlign: TextAlign.center,
              style: t.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          IconButton.filledTonal(
            onPressed: onPlus,
            icon: const Icon(Icons.add_rounded, size: 18),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}
