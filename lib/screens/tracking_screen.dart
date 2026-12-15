import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../services/walk_tracker.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/route_map.dart';
import 'summary_screen.dart';

class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key});

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  late final WalkTracker _tracker;
  final _map = MapController();
  bool _follow = true;
  bool _keepScreenOn = false;
  bool _mapReady = false;

  @override
  void initState() {
    super.initState();
    _tracker = WalkTracker(AppScope.read(context).profile!);
    _tracker.addListener(_onUpdate);
    _tracker.start();
  }

  void _onUpdate() {
    final lat = _tracker.lastLat, lng = _tracker.lastLng;
    if (_follow && lat != null && lng != null) {
      try {
        _map.move(LatLng(lat, lng), _mapReady ? _map.camera.zoom : 17);
        _mapReady = true;
      } catch (_) {
        // Harita henüz çizilmedi.
      }
    }
  }

  @override
  void dispose() {
    _tracker.removeListener(_onUpdate);
    _tracker.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _finish() async {
    HapticFeedback.heavyImpact();
    final nav = Navigator.of(context);
    final state = AppScope.read(context);
    if (_tracker.distanceM < 20) {
      final keep = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Çok kısa bir yürüyüş'),
          content: const Text('20 metreden az yürüdün. Yine de kaydedeyim mi?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Kaydetme'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Kaydet'),
            ),
          ],
        ),
      );
      if (keep == null) return;
      if (!keep) {
        _tracker.finish();
        nav.pop();
        return;
      }
    }
    final walk = _tracker.finish();
    await state.addWalk(walk);
    nav.pushReplacement(
      MaterialPageRoute(
        builder: (_) => SummaryScreen(walk: walk, justFinished: true),
      ),
    );
  }

  Future<bool> _confirmExit() async {
    if (_tracker.elapsedSec < 5) return true;
    final r = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Yürüyüş devam ediyor'),
        content: const Text('Ne yapmak istersin?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, 'discard'),
            child: const Text('Kaydetmeden çık'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, 'continue'),
            child: const Text('Devam et'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(c, 'finish'),
            child: const Text('Bitir ve kaydet'),
          ),
        ],
      ),
    );
    if (r == 'finish') {
      await _finish();
      return false;
    }
    return r == 'discard';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmExit()) nav.pop();
      },
      child: Scaffold(
        body: ListenableBuilder(
          listenable: _tracker,
          builder: (context, _) {
            final tr = _tracker;
            final current = tr.lastLat != null
                ? LatLng(tr.lastLat!, tr.lastLng!)
                : null;
            return Column(
              children: [
                // ---------------- Harita ----------------
                Expanded(
                  flex: 5,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: RouteMap(
                          points: tr.points,
                          current: current,
                          controller: _map,
                          onUserGesture: () {
                            if (_follow) setState(() => _follow = false);
                          },
                        ),
                      ),
                      if (current == null)
                        Positioned.fill(
                          child: Container(
                            color: t.scaffoldBackgroundColor.withValues(
                              alpha: 0.6,
                            ),
                            child: const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircularProgressIndicator(),
                                  SizedBox(height: 12),
                                  Text(
                                    'GPS sinyali aranıyor…',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      SafeArea(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _RoundButton(
                                icon: Icons.close_rounded,
                                onTap: () async {
                                  final nav = Navigator.of(context);
                                  if (await _confirmExit()) nav.pop();
                                },
                              ),
                              const Spacer(),
                              _GpsChip(
                                accuracy: tr.accuracyM,
                                baro: tr.usingBarometer,
                              ),
                              const SizedBox(width: 8),
                              _RoundButton(
                                icon: _keepScreenOn
                                    ? Icons.light_mode_rounded
                                    : Icons.light_mode_outlined,
                                tooltip: 'Ekranı açık tut',
                                active: _keepScreenOn,
                                onTap: () {
                                  setState(
                                    () => _keepScreenOn = !_keepScreenOn,
                                  );
                                  WakelockPlus.toggle(enable: _keepScreenOn);
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!_follow)
                        Positioned(
                          right: 12,
                          bottom: 24,
                          child: _RoundButton(
                            icon: Icons.my_location_rounded,
                            onTap: () {
                              setState(() => _follow = true);
                              _onUpdate();
                            },
                          ),
                        ),
                    ],
                  ),
                ),

                // ---------------- Panel ----------------
                Container(
                  decoration: BoxDecoration(
                    color: t.colorScheme.surface,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 20),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GradeBadge(grade: tr.grade),
                          const SizedBox(height: 8),
                          // Büyük hız göstergesi
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                formatNum(tr.speedKmh),
                                style: t.textTheme.displayLarge?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 76,
                                  height: 1,
                                  color: AppColors.speed,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'km/s',
                                style: t.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: t.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            'Ort. ${formatNum(tr.avgSpeedKmh)} km/s  ·  Tempo ${formatPace(tr.distanceM < 10 ? 0 : tr.elapsedSec / 60 / (tr.distanceM / 1000))} /km',
                            style: t.textTheme.bodySmall?.copyWith(
                              color: t.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              _LiveStat(
                                label: 'Süre',
                                value: formatDuration(tr.elapsedSec),
                                color: AppColors.time,
                              ),
                              _LiveStat(
                                label: 'Mesafe (km)',
                                value: formatKm(tr.distanceM),
                                color: AppColors.distance,
                              ),
                              _LiveStat(
                                label: 'Kalori',
                                value: tr.kcal.round().toString(),
                                color: AppColors.kcal,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              _LiveStat(
                                label: 'Tırmanış',
                                value: '↑${tr.elevationGainM.round()} m',
                                color: AppColors.uphill,
                                small: true,
                              ),
                              _LiveStat(
                                label: 'İniş',
                                value: '↓${tr.elevationLossM.round()} m',
                                color: AppColors.downhill,
                                small: true,
                              ),
                              _LiveStat(
                                label: 'Adım (tahmini)',
                                value: tr.estimatedSteps.toString(),
                                color: t.colorScheme.onSurface,
                                small: true,
                              ),
                            ],
                          ),
                          if (tr.error != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              tr.error!,
                              style: TextStyle(color: t.colorScheme.error),
                            ),
                          ],
                          const SizedBox(height: 18),
                          _Controls(
                            paused: tr.status == TrackerStatus.paused,
                            onPauseResume: () {
                              HapticFeedback.mediumImpact();
                              tr.status == TrackerStatus.paused
                                  ? tr.resume()
                                  : tr.pause();
                            },
                            onFinish: _finish,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _LiveStat extends StatelessWidget {
  const _LiveStat({
    required this.label,
    required this.value,
    required this.color,
    this.small = false,
  });
  final String label;
  final String value;
  final Color color;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            child: Text(
              value,
              style:
                  (small ? t.textTheme.titleMedium : t.textTheme.headlineSmall)
                      ?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: small ? null : color,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
            ),
          ),
          Text(
            label,
            style: t.textTheme.labelSmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Controls extends StatefulWidget {
  const _Controls({
    required this.paused,
    required this.onPauseResume,
    required this.onFinish,
  });
  final bool paused;
  final VoidCallback onPauseResume;
  final VoidCallback onFinish;

  @override
  State<_Controls> createState() => _ControlsState();
}

class _ControlsState extends State<_Controls>
    with SingleTickerProviderStateMixin {
  // Yanlışlıkla bitirmemek için "basılı tut" butonu.
  late final AnimationController _hold =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 900),
      )..addStatusListener((s) {
        if (s == AnimationStatus.completed) {
          widget.onFinish();
          _hold.reset();
        }
      });

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTapDown: (_) => _hold.forward(),
            onTapUp: (_) {
              if (_hold.status != AnimationStatus.completed) {
                _hold.reverse();
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Bitirmek için basılı tut ✋'),
                    duration: Duration(seconds: 1),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            onTapCancel: () => _hold.reverse(),
            child: AnimatedBuilder(
              animation: _hold,
              builder: (_, _) => Container(
                height: 64,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: t.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Stack(
                  children: [
                    FractionallySizedBox(
                      widthFactor: _hold.value,
                      child: Container(color: AppColors.uphill),
                    ),
                    const Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.stop_rounded),
                          SizedBox(width: 6),
                          Text(
                            'Bitir',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: SizedBox(
            height: 64,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: AppColors.brandGradient,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: widget.onPauseResume,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        widget.paused
                            ? Icons.play_arrow_rounded
                            : Icons.pause_rounded,
                        color: const Color(0xFF0B0D10),
                        size: 30,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        widget.paused ? 'Devam et' : 'Duraklat',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          color: Color(0xFF0B0D10),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.active = false,
  });
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final btn = Material(
      color: active ? t.colorScheme.primary : t.colorScheme.surface,
      shape: const CircleBorder(),
      elevation: 4,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Icon(
            icon,
            color: active ? t.colorScheme.onPrimary : t.colorScheme.onSurface,
          ),
        ),
      ),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip!, child: btn);
  }
}

class _GpsChip extends StatelessWidget {
  const _GpsChip({required this.accuracy, required this.baro});
  final double? accuracy;
  final bool baro;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final a = accuracy;
    final (color, label) = a == null
        ? (Colors.grey, 'GPS…')
        : a <= 10
        ? (AppColors.green, 'GPS iyi')
        : a <= 25
        ? (Colors.amber, 'GPS orta')
        : (AppColors.uphill, 'GPS zayıf');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: t.colorScheme.surface,
        borderRadius: BorderRadius.circular(40),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.satellite_alt_rounded, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
          ),
          if (baro) ...[
            const SizedBox(width: 6),
            const Icon(Icons.speed_rounded, size: 14),
          ],
        ],
      ),
    );
  }
}
