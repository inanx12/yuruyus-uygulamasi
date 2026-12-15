import 'package:material_ui/material_ui.dart';

import '../screens/tracking_screen.dart';
import '../services/native_bridge.dart';
import '../services/walk_tracker.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils/format.dart';

/// Konum iznini kontrol edip takip ekranını açar.
Future<void> launchTracking(
  BuildContext context, {
  int backfillSec = 0,
  int backfillSteps = 0,
}) async {
  if (TrackingScreen.isActive) return;
  final msg = await WalkTracker.ensurePermission();
  if (!context.mounted) return;
  if (msg != null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => TrackingScreen(
        backfillSec: backfillSec,
        backfillSteps: backfillSteps,
      ),
    ),
  );
}

/// Bildirimden gelen "Başlat" / "Yürüyüş algılandı" eylemini işler.
Future<void> handleDetectionAction(BuildContext context, NativeAction a) async {
  if (TrackingScreen.isActive) return;
  if (a.type == NativeActionType.start) {
    await launchTracking(
      context,
      backfillSec: a.backfillSec,
      backfillSteps: a.steps,
    );
  } else if (a.type == NativeActionType.detected) {
    final go = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (_) => _DetectedSheet(action: a),
    );
    if (go == true && context.mounted) {
      await launchTracking(
        context,
        backfillSec: a.backfillSec,
        backfillSteps: a.steps,
      );
    }
  }
}

class _DetectedSheet extends StatelessWidget {
  const _DetectedSheet({required this.action});
  final NativeAction action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final sec = action.backfillSec;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _PulseIcon(),
            const SizedBox(height: 16),
            Text(
              'Yürüyüşe çıktın gibi görünüyor',
              textAlign: TextAlign.center,
              style: t.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Kaydetmeye başlarsam şimdiye kadar yürüdüğün kısmı da eklerim.',
              textAlign: TextAlign.center,
              style: TextStyle(color: t.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                _SheetStat(
                  icon: Icons.timer_rounded,
                  color: AppColors.time,
                  value: formatDurationShort(sec),
                  label: 'süredir yürüyorsun',
                ),
                const SizedBox(width: 12),
                _SheetStat(
                  icon: Icons.directions_walk_rounded,
                  color: AppColors.distance,
                  value: action.steps > 0 ? '${action.steps}' : '—',
                  label: 'adım',
                ),
              ],
            ),
            const SizedBox(height: 20),
            GradientButton(
              icon: Icons.play_arrow_rounded,
              label: 'Kaydetmeye başla',
              onTap: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Şimdi değil'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetStat extends StatelessWidget {
  const _SheetStat({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });
  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: t.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: t.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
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
            ),
          ],
        ),
      ),
    );
  }
}

class _PulseIcon extends StatefulWidget {
  const _PulseIcon();

  @override
  State<_PulseIcon> createState() => _PulseIconState();
}

class _PulseIconState extends State<_PulseIcon>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      height: 96,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 60 + 36 * _c.value,
              height: 60 + 36 * _c.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.green.withValues(alpha: 0.35 * (1 - _c.value)),
              ),
            ),
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.brandGradient,
              ),
              child: const Icon(
                Icons.directions_walk_rounded,
                size: 34,
                color: Color(0xFF0B0D10),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Marka gradyanlı büyük buton.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: SizedBox(
            height: 56,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: const Color(0xFF0B0D10)),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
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

// ----------------------------------------------------------------------
// Algılamayı açma akışı
// ----------------------------------------------------------------------

/// Açıklama → izinler → Android'de kayıt. Başarılıysa true.
Future<bool> enableWalkDetectionFlow(BuildContext context) async {
  final state = AppScope.read(context);
  final bridge = NativeBridge.instance;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _DetectionExplainer(),
  );
  if (ok != true || !context.mounted) return false;

  final err = await bridge.requestDetectionPermissions();
  if (!context.mounted) return false;
  if (err != null) {
    _snack(context, err);
    return false;
  }
  final enabled = await bridge.enableDetection();
  if (!context.mounted) return false;
  if (!enabled) {
    _snack(
      context,
      'Algılama başlatılamadı. Telefonunda Google Play Hizmetleri güncel mi?',
    );
    return false;
  }
  await state.setWalkDetection(true);
  if (context.mounted) {
    _snack(context, 'Hazırım! Bir dahaki yürüyüşünde haber vereceğim 🚶');
  }
  return true;
}

Future<void> disableWalkDetection(BuildContext context) async {
  final state = AppScope.read(context);
  await NativeBridge.instance.disableDetection();
  await state.setWalkDetection(false);
}

void _snack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
  );
}

class _DetectionExplainer extends StatelessWidget {
  const _DetectionExplainer();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget row(IconData icon, Color c, String title, String body) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: c, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: t.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: t.textTheme.bodySmall?.copyWith(
                    color: t.colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: _PulseIcon()),
            const SizedBox(height: 12),
            Text(
              'Unutsan bile yakalarım',
              textAlign: TextAlign.center,
              style: t.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Uygulamayı açmadan yürümeye başlarsan birkaç dakika içinde '
              'haber veririm; tek dokunuşla kaydı başlatırsın.',
              textAlign: TextAlign.center,
              style: TextStyle(color: t.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 22),
            row(
              Icons.location_off_rounded,
              AppColors.green,
              'Konumunu kullanmaz',
              'Sadece telefonun hareket sensörüne bakar. Sen "Başlat" diyene '
                  'kadar GPS kapalı kalır.',
            ),
            row(
              Icons.battery_charging_full_rounded,
              AppColors.speed,
              'Pili neredeyse hiç harcamaz',
              'Algılamayı Android\'in düşük enerjili hareket çipi yapar.',
            ),
            row(
              Icons.history_rounded,
              AppColors.time,
              'Kaçırdığın dakikalar sayılır',
              'Bildirime geç bassan bile yürüyüşün başından itibaren süre ve '
                  'adımların eklenir.',
            ),
            row(
              Icons.verified_user_rounded,
              AppColors.kcal,
              'İki izin istenecek',
              '"Fiziksel aktivite" (yürüdüğünü anlamak için) ve "Bildirimler" '
                  '(sana haber vermek için).',
            ),
            const SizedBox(height: 6),
            GradientButton(
              icon: Icons.auto_awesome_rounded,
              label: 'Algılamayı aç',
              onTap: () => Navigator.pop(context, true),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Vazgeç'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ana sayfadaki tanıtım kartı.
class DetectionPromoCard extends StatelessWidget {
  const DetectionPromoCard({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final state = AppScope.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.green.withValues(alpha: 0.18),
              AppColors.lime.withValues(alpha: 0.04),
            ],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: const BoxDecoration(
                gradient: AppColors.brandGradient,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.auto_awesome_rounded,
                color: Color(0xFF0B0D10),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Yeni: Yürüyüşünü ben fark edeyim',
                    style: t.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Başlatmayı unutursan bildirim gönderirim. Konum kullanmaz.',
                    style: t.textTheme.bodySmall?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    onPressed: () => enableWalkDetectionFlow(context),
                    child: const Text('Aç'),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Kapat',
              icon: const Icon(Icons.close_rounded, size: 20),
              onPressed: state.dismissDetectionPromo,
            ),
          ],
        ),
      ),
    );
  }
}

/// Profil ekranındaki ayar satırı (ikon + başlık + açıklama + anahtar).
class SmartToggle extends StatelessWidget {
  const SmartToggle({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.badge,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: t.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: t.colorScheme.primary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            badge!,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: t.colorScheme.onPrimary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: t.textTheme.bodySmall?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}
