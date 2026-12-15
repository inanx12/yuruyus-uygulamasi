import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/walk.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils/format.dart';
import 'summary_screen.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = Theme.of(context);
    final walks = state.walks;

    return SafeArea(
      child: walks.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('👟', style: TextStyle(fontSize: 64)),
                    const SizedBox(height: 12),
                    Text(
                      'Henüz yürüyüş yok',
                      style: t.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'İlk yürüyüşünü başlat, burada rotanla birlikte görünsün.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: t.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              itemCount: walks.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Text(
                    'Geçmiş',
                    style: t.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  );
                }
                return WalkCard(walk: walks[i - 1]);
              },
            ),
    );
  }
}

class WalkCard extends StatelessWidget {
  const WalkCard({super.key, required this.walk});
  final Walk walk;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final date = DateFormat(
      'd MMM, EEE · HH:mm',
      'tr_TR',
    ).format(walk.startedAt);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => SummaryScreen(walk: walk))),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: AppColors.brandGradient,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.directions_walk_rounded,
                      color: Color(0xFF0B0D10),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${formatKm(walk.distanceM)} km yürüyüş',
                          style: t.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          date,
                          style: t.textTheme.bodySmall?.copyWith(
                            color: t.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _Chip(
                    Icons.timer_rounded,
                    AppColors.time,
                    formatDurationShort(walk.durationSec),
                  ),
                  _Chip(
                    Icons.local_fire_department_rounded,
                    AppColors.kcal,
                    '${walk.kcal.round()} kcal',
                  ),
                  _Chip(
                    Icons.speed_rounded,
                    AppColors.speed,
                    '${formatNum(walk.avgSpeedKmh)} km/s',
                  ),
                  _Chip(
                    Icons.north_east_rounded,
                    AppColors.uphill,
                    '${walk.elevationGainM.round()} m',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _MiniTerrain(walk: walk),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.icon, this.color, this.text);
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

class _MiniTerrain extends StatelessWidget {
  const _MiniTerrain({required this.walk});
  final Walk walk;

  @override
  Widget build(BuildContext context) {
    final total = walk.uphillM + walk.flatM + walk.downhillM;
    if (total <= 0) return const SizedBox.shrink();
    int f(double v) => (v / total * 1000).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 6,
        child: Row(
          children: [
            if (walk.uphillM > 0)
              Expanded(
                flex: f(walk.uphillM).clamp(1, 1000),
                child: Container(color: AppColors.uphill),
              ),
            if (walk.flatM > 0)
              Expanded(
                flex: f(walk.flatM).clamp(1, 1000),
                child: Container(color: AppColors.flat),
              ),
            if (walk.downhillM > 0)
              Expanded(
                flex: f(walk.downhillM).clamp(1, 1000),
                child: Container(color: AppColors.downhill),
              ),
          ],
        ),
      ),
    );
  }
}
