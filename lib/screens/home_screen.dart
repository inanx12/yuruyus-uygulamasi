import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/detection_ui.dart';
import '../widgets/health_ui.dart';
import '../widgets/streak_ui.dart';
import 'history_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final profile = state.profile!;
    final t = Theme.of(context);
    final now = DateTime.now();
    final todayKm = state.distanceOn(now) / 1000;
    final progress = profile.dailyGoalKm <= 0
        ? 0.0
        : todayKm / profile.dailyGoalKm;
    final remaining = (profile.dailyGoalKm - todayKm).clamp(0, 999);
    final streak = state.streak;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          // ---- Başlık ----
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${greeting()}${profile.name.isEmpty ? '' : ', ${profile.name}'} 👋',
                      style: t.textTheme.titleMedium?.copyWith(
                        color: t.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      'Hazır mısın?',
                      style: t.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              if (state.streakEnabled) _StreakChip(streak: streak),
            ],
          ),
          const SizedBox(height: 20),

          // ---- Günlük hedef halkası ----
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  ProgressRing(
                    progress: progress,
                    size: 128,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          formatNum(todayKm),
                          style: t.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          '/ ${formatNum(profile.dailyGoalKm)} km',
                          style: t.textTheme.labelMedium?.copyWith(
                            color: t.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          progress >= 1
                              ? 'Hedef tamam! 🎉'
                              : progress > 0
                              ? '%${(progress * 100).round()} tamamlandı'
                              : 'Bugünkü hedef',
                          style: t.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          progress >= 1
                              ? 'Bugün kendini aştın. Yarın da buradayız!'
                              : '${formatNum(remaining.toDouble())} km kaldı. Sen yaparsın!',
                          style: t.textTheme.bodyMedium?.copyWith(
                            color: t.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _MiniStat(
                          icon: Icons.local_fire_department_rounded,
                          color: AppColors.kcal,
                          text: '${state.kcalOn(now).round()} kcal',
                        ),
                        const SizedBox(height: 6),
                        _MiniStat(
                          icon: Icons.timer_rounded,
                          color: AppColors.time,
                          text: formatDurationShort(state.durationOn(now)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ---- Başla butonu ----
          _StartButton(onTap: () => launchTracking(context)),
          const SizedBox(height: 16),

          if (state.streakEnabled) ...[
            const StreakCard(),
            const SizedBox(height: 16),
          ],

          if (state.healthConnected && state.todaySteps != null) ...[
            StepsTodayCard(steps: state.todaySteps!),
            const SizedBox(height: 16),
          ],

          if (!state.walkDetection &&
              !state.detectionPromoDismissed &&
              Theme.of(context).platform == TargetPlatform.android) ...[
            const DetectionPromoCard(),
            const SizedBox(height: 16),
          ],

          // ---- Günün motivasyonu ----
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: t.colorScheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Icon(Icons.bolt_rounded, color: t.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    motivationOfTheDay(),
                    style: t.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ---- Haftalık ----
          const SectionTitle('Son 7 gün'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
              child: WeeklyBars(
                values: state.last7DaysKm(),
                goalKm: profile.dailyGoalKm,
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ---- Rekorlar ----
          const SectionTitle('Rekorların 🏆'),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.45,
            children: [
              MetricTile(
                icon: Icons.route_rounded,
                color: AppColors.distance,
                value: formatNum(state.totalKm),
                unit: 'km',
                label: 'Toplam mesafe',
              ),
              MetricTile(
                icon: Icons.local_fire_department_rounded,
                color: AppColors.kcal,
                value: state.totalKcal.round().toString(),
                unit: 'kcal',
                label: 'Toplam kalori',
              ),
              MetricTile(
                icon: Icons.emoji_events_rounded,
                color: AppColors.time,
                value: formatNum(state.longestKm),
                unit: 'km',
                label: 'En uzun yürüyüş',
              ),
              MetricTile(
                icon: Icons.speed_rounded,
                color: AppColors.speed,
                value: formatNum(state.bestAvgSpeed),
                unit: 'km/s',
                label: 'En hızlı ortalama',
              ),
            ],
          ),
          if (state.walks.isNotEmpty) ...[
            const SizedBox(height: 16),
            const SectionTitle('Son yürüyüş'),
            WalkCard(walk: state.walks.first),
          ],
        ],
      ),
    );
  }
}

class _StreakChip extends StatelessWidget {
  const _StreakChip({required this.streak});
  final int streak;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final active = streak > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: active
            ? AppColors.kcal.withValues(alpha: 0.15)
            : t.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(40),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(active ? '🔥' : '💤', style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 4),
          Text(
            '$streak gün',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: active ? AppColors.kcal : t.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.icon,
    required this.color,
    required this.text,
  });
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 18, color: color),
      const SizedBox(width: 6),
      Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
    ],
  );
}

class _StartButton extends StatelessWidget {
  const _StartButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.green.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 22),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.directions_walk_rounded,
                  size: 30,
                  color: Color(0xFF0B0D10),
                ),
                SizedBox(width: 10),
                Text(
                  'Yürüyüşe Başla',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0B0D10),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
