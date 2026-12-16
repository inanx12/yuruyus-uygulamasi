import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../services/native_bridge.dart';
import '../services/walk_tracker.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/route_map.dart';
import 'summary_screen.dart';

class TrackingScreen extends StatefulWidget {
  const TrackingScreen({
    super.key,
    this.backfillSec = 0,
    this.backfillSteps = 0,
  });

  /// Yürüyüş algılamadan gelindiyse: geriye dönük eklenecek süre ve adım.
  final int backfillSec;
  final int backfillSteps;

  /// Şu an bir yürüyüş kaydediliyor mu? (Bildirimden ikinci kez
  /// başlatılmasın diye.)
  static bool isActive = false;

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  late final WalkTracker _tracker;
  final _map = MapController();
  bool _follow = true;
  bool _keepScreenOn = false;
  bool _mapReady = false;
  bool _finishing = false;
  StreamSubscription<NativeAction>? _actionSub;

  /// Bu yürüyüşte günlük mesafe hedefi geçildi mi (kutlama bir kez).
  late bool _goalCelebrated;
  bool _showGoalBanner = false;
  Timer? _goalTimer;
  late final double _kmBefore;
  late final double _goalKm;

  @override
  void initState() {
    super.initState();
    TrackingScreen.isActive = true;
    final state = AppScope.read(context);
    _kmBefore = state.distanceOn(DateTime.now()) / 1000;
    _goalKm = state.goal.km;
    _goalCelebrated =
        !state.streakEnabled || state.todayDone || !state.goal.usesDistance;
    _tracker =
        WalkTracker(
            state.profile!,
            autoPauseEnabled: state.autoPause,
            autoFinishEnabled: state.autoFinish,
          )
          ..onAutoPauseChanged = _onAutoPauseChanged
          ..onStopSuggested = _onStopSuggested
          ..onAutoFinish = () => _finish(auto: true);
    _tracker.addListener(_onUpdate);
    _tracker.start(
      backfillSec: widget.backfillSec,
      backfillSteps: widget.backfillSteps,
    );
    NativeBridge.instance.setTracking(true);
    _actionSub = NativeBridge.instance.actions.listen((a) {
      switch (a.type) {
        case NativeActionType.finish:
          _finish(auto: true);
        case NativeActionType.keepGoing:
          _tracker.dismissStopSuggestion();
        default:
          break;
      }
    });
  }

  bool get _inForeground =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  void _onAutoPauseChanged(bool paused) {
    HapticFeedback.mediumImpact();
  }

  void _onStopSuggested() {
    HapticFeedback.heavyImpact();
    // Uygulama açıksa ekrandaki kart yeterli; arka plandaysa bildirim.
    if (!_inForeground) NativeBridge.instance.showStopPrompt();
  }

  void _keepGoing() {
    HapticFeedback.selectionClick();
    _tracker.dismissStopSuggestion();
    NativeBridge.instance.cancelStopPrompt();
  }

  void _onUpdate() {
    // Günlük hedef bu yürüyüşte geçildi: anında kutla (kayıt, yürüyüş
    // kaydedilince yapılır; büyük kutlama özet ekranında).
    if (!_goalCelebrated && _kmBefore + _tracker.distanceM / 1000 >= _goalKm) {
      _goalCelebrated = true;
      HapticFeedback.heavyImpact();
      Future.delayed(
        const Duration(milliseconds: 180),
        HapticFeedback.heavyImpact,
      );
      setState(() => _showGoalBanner = true);
      _goalTimer = Timer(const Duration(seconds: 8), () {
        if (mounted) setState(() => _showGoalBanner = false);
      });
    }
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
    TrackingScreen.isActive = false;
    _goalTimer?.cancel();
    _actionSub?.cancel();
    NativeBridge.instance.setTracking(false);
    _tracker.removeListener(_onUpdate);
    _tracker.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _finish({bool auto = false}) async {
    if (_finishing || !mounted) return;
    _finishing = true;
    HapticFeedback.heavyImpact();
    NativeBridge.instance.cancelStopPrompt();
    final nav = Navigator.of(context);
    final state = AppScope.read(context);
    if (auto && _tracker.distanceM < 20) {
      // Otomatik bitişte kısa kayıt sessizce atılır.
      _tracker.finish();
      nav.pop();
      return;
    }
    if (!auto && _tracker.distanceM < 20) {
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
      if (keep == null) {
        _finishing = false;
        return;
      }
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
            child: const FittedBox(child: Text('Bitir ve kaydet')),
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
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            child: tr.stopSuggested
                                ? _StopSuggestionCard(
                                    key: const ValueKey('stop'),
                                    secondsLeft: tr.secondsUntilAutoFinish,
                                    onFinish: () => _finish(),
                                    onKeepGoing: _keepGoing,
                                  )
                                : _showGoalBanner
                                ? _StatusPill(
                                    key: const ValueKey('goal'),
                                    icon: Icons.local_fire_department_rounded,
                                    text:
                                        'Günlük hedef tamam! Seri '
                                        '${AppScope.read(context).streak + 1} gün 🔥',
                                    color: AppColors.kcal,
                                  )
                                : tr.status == TrackerStatus.paused
                                ? const _StatusPill(
                                    key: ValueKey('paused'),
                                    icon: Icons.pause_circle_filled_rounded,
                                    text: 'Duraklatıldı',
                                    color: AppColors.time,
                                  )
                                : tr.autoPaused
                                ? const _StatusPill(
                                    key: ValueKey('auto'),
                                    icon: Icons.motion_photos_paused_rounded,
                                    text: 'Otomatik duraklatıldı · yürüyünce devam eder',
                                    color: Color(0xFFF5A524),
                                  )
                                : GradeBadge(
                                    key: const ValueKey('grade'),
                                    grade: tr.grade,
                                  ),
                          ),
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
                          if (tr.backfilledSec > 0) ...[
                            const SizedBox(height: 8),
                            _BackfillChip(
                              seconds: tr.backfilledSec,
                              steps: tr.backfilledSteps,
                            ),
                          ],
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

/// Durum hapı: "Otomatik duraklatıldı" vb.
class _StatusPill extends StatelessWidget {
  const _StatusPill({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
  });
  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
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
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Durdun gibi görünüyor" kartı: Bitir / Devam ediyorum.
class _StopSuggestionCard extends StatelessWidget {
  const _StopSuggestionCard({
    super.key,
    required this.secondsLeft,
    required this.onFinish,
    required this.onKeepGoing,
  });
  final int secondsLeft;
  final VoidCallback onFinish;
  final VoidCallback onKeepGoing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    const amber = Color(0xFFF5A524);
    final m = secondsLeft ~/ 60, s = secondsLeft % 60;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: amber.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.hourglass_bottom_rounded, color: amber),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Durdun gibi görünüyor',
                  style: t.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Cevap vermezsen $m:${s.toString().padLeft(2, '0')} sonra '
            'yürüyüşü kendim kaydedeceğim.',
            style: t.textTheme.bodySmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onKeepGoing,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const FittedBox(child: Text('Devam ediyorum')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: onFinish,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const FittedBox(child: Text('Bitir ve kaydet')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "✓ Algılanan ilk 3 dk eklendi" bilgisi.
class _BackfillChip extends StatelessWidget {
  const _BackfillChip({required this.seconds, required this.steps});
  final int seconds;
  final int steps;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: t.colorScheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(40),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.history_rounded, size: 15, color: t.colorScheme.primary),
          const SizedBox(width: 5),
          Text(
            'Algılanan ilk ${formatDurationShort(seconds)} · $steps adım eklendi',
            style: t.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: t.colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}
