import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../services/activity.dart';
import '../state/app_state.dart';
import '../widgets/activity_chart.dart';
import '../widgets/health_ui.dart';

enum _Metric { steps, kcal }

/// Günlük aktivite: saat saat adım ve tahmini aktif kalori, bir saate
/// dokununca 10 dakikalık ayrıntı.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  /// Health Connect, izin verilmeden önceki 30 günü okutur.
  static const maxDaysBack = 29;

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  late DateTime _day = _today;
  DayActivity? _data;
  bool _loading = true;
  _Metric _metric = _Metric.steps;
  int? _hour;
  int _loadId = 0;

  static DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool get _isToday => _day == _today;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    if (!_loading) setState(() => _loading = true);
    final d = await AppScope.read(context).activityFor(_day);
    if (!mounted || id != _loadId) return;
    setState(() {
      _data = d;
      _loading = false;
      // Varsayılan: bugünse şimdiki saat (hareket varsa), değilse en
      // hareketli saat.
      final now = DateTime.now().hour;
      _hour = _isToday && d != null && d.hourlySteps[now] > 0
          ? now
          : d?.peakHour;
    });
  }

  void _shift(int days) {
    final next = DateTime(_day.year, _day.month, _day.day + days);
    if (next.isAfter(_today)) return;
    if (_today.difference(next).inDays > ActivityScreen.maxDaysBack) return;
    HapticFeedback.selectionClick();
    _day = next;
    _load();
  }

  String get _dayTitle {
    final diff = _today.difference(_day).inDays;
    if (diff == 0) return 'Bugün';
    if (diff == 1) return 'Dün';
    return DateFormat('d MMMM EEEE', 'tr_TR').format(_day);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    AppScope.of(context); // profil/yürüyüş değişince yeniden çiz
    final d = _data;
    final canBack = _today.difference(_day).inDays < ActivityScreen.maxDaysBack;

    return Scaffold(
      appBar: AppBar(title: const Text('Günlük aktivite')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            // ---- Gün seçimi ----
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: 'Önceki gün',
                  onPressed: canBack ? () => _shift(-1) : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: Column(
                      key: ValueKey(_day),
                      children: [
                        Text(
                          _dayTitle,
                          style: t.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          DateFormat('d MMMM y', 'tr_TR').format(_day),
                          style: t.textTheme.labelSmall?.copyWith(
                            color: t.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'Sonraki gün',
                  onPressed: _isToday ? null : () => _shift(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_loading && d == null)
              const Padding(
                padding: EdgeInsets.only(top: 80),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (d != null) ...[
              if (!d.hasSteps) const _NoStepsNote(),
              _Summary(data: d, loading: _loading),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<_Metric>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: _Metric.steps,
                      label: Text('Adım'),
                      icon: Icon(Icons.directions_walk_rounded),
                    ),
                    ButtonSegment(
                      value: _Metric.kcal,
                      label: Text('Kalori'),
                      icon: Icon(Icons.local_fire_department_rounded),
                    ),
                  ],
                  selected: {_metric},
                  onSelectionChanged: (v) => setState(() => _metric = v.first),
                ),
              ),
              const SizedBox(height: 12),
              _ChartCard(
                data: d,
                metric: _metric,
                hour: _hour,
                nowHour: _isToday ? DateTime.now().hour : null,
                onSelect: (h) {
                  HapticFeedback.selectionClick();
                  setState(() => _hour = h);
                },
              ),
              const SizedBox(height: 12),
              if (_hour != null)
                _HourDetail(data: d, hour: _hour!, metric: _metric),
              const SizedBox(height: 14),
              Text(
                'Adımlar Health Connect\'ten gelir (telefon, saat, Samsung '
                'Health…). Aktif kalori; adım uzunluğun ve kilonla tahmin '
                'edilir, Patika yürüyüşlerinde hız ve eğim de hesaba katılır. '
                'Dinlenme kalorisi dahil değildir; bu yüzden Samsung Health\'ten '
                'düşük görünebilir.',
                style: t.textTheme.bodySmall?.copyWith(
                  color: t.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NoStepsNote extends StatelessWidget {
  const _NoStepsNote();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      color: hcColor.withValues(alpha: 0.10),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.favorite_rounded, color: hcColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Adımlar Health Connect\'ten okunuyor. Profil › Bağlantılar\'dan '
                'bağlanınca gün boyu attığın adımları saat saat görürsün. Şimdilik '
                'yalnızca Patika yürüyüşlerin görünüyor.',
                style: t.textTheme.bodySmall?.copyWith(height: 1.35),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.data, required this.loading});
  final DayActivity data;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, Color c, double value, String label) => Expanded(
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: c, size: 20),
              const SizedBox(height: 6),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: value),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => Text(
                  formatCount(v),
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w900),
                ),
              ),
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return AnimatedOpacity(
      opacity: loading ? 0.5 : 1,
      duration: const Duration(milliseconds: 200),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tile(
              Icons.directions_walk_rounded,
              stepsBarColor,
              data.totalSteps.toDouble(),
              'adım',
            ),
            const SizedBox(width: 8),
            tile(
              Icons.local_fire_department_rounded,
              kcalBarColor,
              data.totalKcal,
              'aktif kcal (tahmini)',
            ),
            const SizedBox(width: 8),
            tile(
              Icons.schedule_rounded,
              const Color(0xFFA78BFA),
              data.activeHours.toDouble(),
              'hareketli saat',
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.data,
    required this.metric,
    required this.hour,
    required this.nowHour,
    required this.onSelect,
  });

  final DayActivity data;
  final _Metric metric;
  final int? hour;
  final int? nowHour;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final steps = metric == _Metric.steps;
    final values = steps
        ? [for (final v in data.hourlySteps) v.toDouble()]
        : data.hourlyKcal;
    // Seçili ölçüye göre en yüksek saat (adımda adım, kaloride kalori).
    int? peak;
    for (var h = 0; h < 24; h++) {
      if (values[h] > 0 && (peak == null || values[h] > values[peak])) peak = h;
    }
    final hasWalk = data.walking.any((w) => w);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              steps ? 'Saatlik adım' : 'Saatlik aktif kalori',
              style: t.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              data.isEmpty
                  ? 'Bu gün için kayıtlı hareket yok.'
                  : peak == null
                  ? 'Bir saate dokun, 10 dakikalık ayrıntı açılsın.'
                  : steps
                  ? 'En hareketli saat ${_range(peak)} · bir saate dokun'
                  : 'En çok yakılan saat ${_range(peak)} · bir saate dokun',
              style: t.textTheme.bodySmall?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            HourlyBarChart(
              values: values,
              color: steps ? stepsBarColor : kcalBarColor,
              minScale: steps ? 100 : 10,
              selected: hour,
              walking: data.hourlyWalking,
              nowHour: nowHour,
              animationKey: '${data.day}-${metric.name}',
              onSelect: onSelect,
            ),
            if (hasWalk)
              Row(
                children: [
                  Icon(
                    Icons.directions_walk_rounded,
                    size: 14,
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Patika yürüyüşü',
                    style: t.textTheme.labelSmall?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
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

String _hh(int h) => '${h.toString().padLeft(2, '0')}:00';
String _range(int h) => '${_hh(h)}–${_hh((h + 1) % 24)}';

class _HourDetail extends StatelessWidget {
  const _HourDetail({
    required this.data,
    required this.hour,
    required this.metric,
  });

  final DayActivity data;
  final int hour;
  final _Metric metric;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final steps = metric == _Metric.steps;
    final s = data.hourlySteps[hour];
    final k = data.hourlyKcal[hour];
    final values = steps
        ? [for (final v in data.stepsInHour(hour)) v.toDouble()]
        : data.kcalInHour(hour);
    final walked = data.hourlyWalking[hour];
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  _range(hour),
                  style: t.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const Spacer(),
                Text(
                  '${formatCount(s)} adım · ~${formatCount(k)} kcal',
                  style: t.textTheme.bodySmall?.copyWith(
                    color: t.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            if (walked)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '🚶 Bu saatte bir Patika yürüyüşün var',
                  style: t.textTheme.labelSmall?.copyWith(
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 10),
            if (s == 0 && k < 0.5)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Center(
                  child: Text(
                    'Bu saatte hareket yok 😴',
                    style: t.textTheme.bodyMedium?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              SlotBars(
                values: values,
                hour: hour,
                color: steps ? stepsBarColor : kcalBarColor,
              ),
          ],
        ),
      ),
    );
  }
}
