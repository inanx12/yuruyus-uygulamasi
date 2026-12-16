import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/walk.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/health_ui.dart';
import '../widgets/route_map.dart';
import '../widgets/streak_ui.dart';

class SummaryScreen extends StatelessWidget {
  const SummaryScreen({
    super.key,
    required this.walk,
    this.justFinished = false,
  });

  final Walk walk;
  final bool justFinished;

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Yürüyüş silinsin mi?'),
        content: const Text('Bu işlem geri alınamaz.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await AppScope.read(context).deleteWalk(walk.id);
      if (context.mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final date = DateFormat(
      'd MMMM y, EEEE · HH:mm',
      'tr_TR',
    ).format(walk.startedAt);

    return Scaffold(
      appBar: AppBar(
        title: Text(justFinished ? 'Harika iş! 🎉' : 'Yürüyüş detayı'),
        actions: [
          IconButton(
            tooltip: 'Sil',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => _delete(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          if (justFinished) const _CelebrateOnce(),
          Row(
            children: [
              Expanded(
                child: Text(
                  date,
                  style: t.textTheme.bodyMedium?.copyWith(
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              HcSyncBadge(walk: walk),
            ],
          ),
          const SizedBox(height: 12),

          // Harita
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: SizedBox(
              height: 240,
              child: walk.points.length >= 2
                  ? RouteMap(points: walk.points, fit: true)
                  : Container(
                      color: t.colorScheme.surfaceContainerHighest,
                      child: const Center(child: Text('Rota kaydedilmedi')),
                    ),
            ),
          ),
          const SizedBox(height: 16),

          // Kahraman kart
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: AppColors.brandGradient,
              borderRadius: BorderRadius.circular(24),
            ),
            child: DefaultTextStyle(
              style: const TextStyle(color: Color(0xFF0B0D10)),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${formatKm(walk.distanceM)} km',
                          style: const TextStyle(
                            fontSize: 40,
                            fontWeight: FontWeight.w900,
                            height: 1,
                            color: Color(0xFF0B0D10),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          funEquivalent(walk.kcal),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0B0D10),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.emoji_events_rounded,
                    size: 48,
                    color: Color(0xFF0B0D10),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.98,
            children: [
              MetricTile(
                icon: Icons.timer_rounded,
                color: AppColors.time,
                value: formatDuration(walk.durationSec),
                unit: '',
                label: 'Süre',
              ),
              MetricTile(
                icon: Icons.local_fire_department_rounded,
                color: AppColors.kcal,
                value: walk.kcal.round().toString(),
                unit: 'kcal',
                label: 'Toplam kalori',
              ),
              MetricTile(
                icon: Icons.bolt_rounded,
                color: AppColors.kcal,
                value: walk.activeKcal.round().toString(),
                unit: 'kcal',
                label: 'Aktif kalori',
              ),
              MetricTile(
                icon: Icons.speed_rounded,
                color: AppColors.speed,
                value: formatNum(walk.avgSpeedKmh),
                unit: 'km/s',
                label: 'Ort. hız',
              ),
              MetricTile(
                icon: Icons.rocket_launch_rounded,
                color: AppColors.speed,
                value: formatNum(walk.maxSpeedMps * 3.6),
                unit: 'km/s',
                label: 'Maks. hız',
              ),
              MetricTile(
                icon: Icons.av_timer_rounded,
                color: AppColors.time,
                value: formatPace(walk.paceMinPerKm),
                unit: '/km',
                label: 'Tempo',
              ),
              MetricTile(
                icon: Icons.north_east_rounded,
                color: AppColors.uphill,
                value: walk.elevationGainM.round().toString(),
                unit: 'm',
                label: 'Tırmanış',
              ),
              MetricTile(
                icon: Icons.south_east_rounded,
                color: AppColors.downhill,
                value: walk.elevationLossM.round().toString(),
                unit: 'm',
                label: 'İniş',
              ),
              MetricTile(
                icon: Icons.directions_walk_rounded,
                color: AppColors.distance,
                value: walk.steps.toString(),
                unit: '',
                label: 'Adım ≈',
              ),
            ],
          ),
          const SizedBox(height: 16),

          const SectionTitle('Yol tipi'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: TerrainBar(
                uphillM: walk.uphillM,
                flatM: walk.flatM,
                downhillM: walk.downhillM,
              ),
            ),
          ),
          const SizedBox(height: 16),

          const SectionTitle('Yükseklik profili'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 16, 16, 12),
              child: ElevationChart(points: walk.points),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Kalori; kilon, boyun, yaşın, cinsiyetin, hızın ve yolun eğimi '
            'kullanılarak (ACSM + Minetti modelleri) hesaplandı. Aktif kalori, '
            'dinlenirken zaten yakacağın kısmı çıkarır.',
            style: t.textTheme.bodySmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
          if (justFinished) ...[
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Tamam'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Özet ekranı açılınca, bu yürüyüşle günlük hedef tamamlandıysa kutlar.
class _CelebrateOnce extends StatefulWidget {
  const _CelebrateOnce();

  @override
  State<_CelebrateOnce> createState() => _CelebrateOnceState();
}

class _CelebrateOnceState extends State<_CelebrateOnce> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) maybeCelebrate(context);
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
