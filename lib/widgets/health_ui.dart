import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/walk.dart';
import '../screens/privacy_screen.dart';
import '../services/health_connect.dart';
import '../screens/activity_screen.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'activity_chart.dart';
import 'detection_ui.dart';

/// Health Connect'in tanınan rengi (mavi-mor).
const hcColor = Color(0xFF4F7CFF);

final _stepFmt = NumberFormat.decimalPattern('tr_TR');

void _snack(
  BuildContext context,
  String msg, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      action: actionLabel == null
          ? null
          : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
    ),
  );
}

/// Açıklama → Health Connect izin ekranı → geçmişi aktar.
Future<void> connectHealthFlow(BuildContext context) async {
  final state = AppScope.read(context);
  final hc = HealthConnect.instance;

  await state.refreshHealth();
  if (!context.mounted) return;
  if (state.hcAvailability != HcAvailability.available) {
    await hc.openInstall();
    return;
  }

  final go = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _HealthExplainer(),
  );
  if (go != true || !context.mounted) return;

  final (p, synced) = await state.connectHealth();
  if (!context.mounted) return;
  if (!p.any && state.hcRequestError != null) {
    _snack(
      context,
      'Health Connect izin ekranı açılamadı (${state.hcRequestError}). '
      'İzinleri Health Connect ayarlarından verebilirsin.',
      actionLabel: 'Ayarlar',
      onAction: hc.openSettings,
    );
    return;
  }
  if (!p.any) {
    // Android, iki kez reddedilen izin ekranını bir daha göstermez; o yüzden
    // Health Connect ayarlarına giden bir yol da sunuyoruz.
    _snack(
      context,
      'İzin verilmedi. Fikrini değiştirirsen Health Connect ayarlarından '
      'açabilirsin.',
      actionLabel: 'Ayarlar',
      onAction: hc.openSettings,
    );
    return;
  }
  final parts = <String>[
    if (synced > 0) '$synced yürüyüş aktarıldı',
    if (p.steps && state.todaySteps != null)
      'bugün ${_stepFmt.format(state.todaySteps)} adım',
  ];
  _snack(
    context,
    parts.isEmpty
        ? 'Health Connect\'e bağlandı ✓'
        : 'Bağlandı ✓ ${parts.join(', ')}',
  );
}

Future<void> disconnectHealthFlow(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Bağlantı kesilsin mi?'),
      content: const Text(
        'Patika artık Health Connect\'e yazmayacak ve adımlarını okumayacak. '
        'Önceden aktarılan yürüyüşler Health Connect\'te kalır; istersen '
        'oradan silebilirsin.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Bağlantıyı kes'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await AppScope.read(context).disconnectHealth();
}

// ----------------------------------------------------------------------
// Açıklama sayfası
// ----------------------------------------------------------------------

class _HealthExplainer extends StatelessWidget {
  const _HealthExplainer();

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
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SyncHeader(),
            const SizedBox(height: 14),
            Text(
              'Sağlık uygulamalarınla senkron',
              textAlign: TextAlign.center,
              style: t.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Health Connect, Android\'in ortak sağlık kasası. Samsung Health, '
              'Google Fit ve akıllı saatin de verilerini burada buluşturur.',
              textAlign: TextAlign.center,
              style: TextStyle(color: t.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 22),
            row(
              Icons.upload_rounded,
              AppColors.green,
              'Yürüyüşlerin her yerde',
              'Süre, mesafe, kalori, tırmanış ve rota diğer sağlık '
                  'uygulamalarında da görünür. Geçmiş yürüyüşlerin de aktarılır.',
            ),
            row(
              Icons.directions_walk_rounded,
              hcColor,
              'Günlük adımın burada',
              'Telefonunun ve saatinin saydığı adımları ana sayfada görürsün.',
            ),
            row(
              Icons.lock_rounded,
              AppColors.time,
              'Veriler telefonunda kalır',
              'Patika\'nın sunucusu yok. Hangi veriye izin vereceğini sen '
                  'seçersin, istediğin an geri alırsın.',
            ),
            row(
              Icons.info_outline_rounded,
              AppColors.kcal,
              'Samsung Health kullanıyorsan',
              'Samsung Health › Ayarlar › Health Connect\'te senkronun açık '
                  'olduğundan emin ol.',
            ),
            const SizedBox(height: 6),
            GradientButton(
              icon: Icons.link_rounded,
              label: 'Devam et',
              onTap: () => Navigator.pop(context, true),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Vazgeç'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PrivacyScreen()),
                  ),
                  child: const Text('Gizlilik'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Patika ⇄ Health Connect görseli.
class _SyncHeader extends StatelessWidget {
  const _SyncHeader();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget bubble(Widget child, Gradient g) => Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        gradient: g,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Center(child: child),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        bubble(
          const Icon(Icons.route_rounded, color: Color(0xFF0B0D10), size: 32),
          AppColors.brandGradient,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Icon(
            Icons.sync_alt_rounded,
            color: t.colorScheme.onSurfaceVariant,
            size: 28,
          ),
        ),
        bubble(
          const Icon(Icons.favorite_rounded, color: Colors.white, size: 30),
          const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF6E9BFF), Color(0xFF3D5AFE)],
          ),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------------
// Profil: bağlantı kartı
// ----------------------------------------------------------------------

class HealthConnectCard extends StatelessWidget {
  const HealthConnectCard({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final state = AppScope.of(context);
    final p = state.hcPermissions;
    final connected = state.healthConnected;

    final (String subtitle, String? button) = switch (state.hcAvailability) {
      HcAvailability.unavailable => (
        'Telefonunda yüklü değil. Yükleyince yürüyüşlerin Samsung Health ve '
            'diğer uygulamalarda da görünür.',
        'Yükle',
      ),
      HcAvailability.needsUpdate => (
        'Health Connect\'in güncellenmesi gerekiyor.',
        'Güncelle',
      ),
      HcAvailability.available when connected => (
        state.hcSynced.isEmpty
            ? 'Bağlı'
            : 'Bağlı · ${state.hcSynced.length} yürüyüş aktarıldı',
        null,
      ),
      HcAvailability.available => (
        'Yürüyüşlerin Samsung Health, Google Fit ve diğerlerinde görünsün; '
            'günlük adımın burada.',
        'Bağlan',
      ),
    };

    Widget perm(bool ok, String label) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.remove_circle_outline,
            size: 18,
            color: ok ? AppColors.green : t.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: t.textTheme.bodySmall?.copyWith(
                color: ok ? null : t.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: hcColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.favorite_rounded,
                    color: hcColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Health Connect',
                            style: t.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (connected) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.verified_rounded,
                              size: 16,
                              color: AppColors.green,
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
              ],
            ),
            if (button != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => connectHealthFlow(context),
                icon: Icon(
                  button == 'Bağlan'
                      ? Icons.link_rounded
                      : Icons.download_rounded,
                ),
                label: Text(button),
              ),
            ],
            if (connected) ...[
              const SizedBox(height: 8),
              perm(p.write, 'Yürüyüşleri yaz (süre, mesafe, kalori, tırmanış)'),
              perm(p.route, 'Rotayı da yaz'),
              perm(p.steps, 'Günlük adımı oku'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (!p.write || !p.route || !p.steps)
                    OutlinedButton.icon(
                      onPressed: () => connectHealthFlow(context),
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: const Text('İzinleri düzenle'),
                    ),
                  OutlinedButton.icon(
                    onPressed: HealthConnect.instance.openSettings,
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Health Connect\'i aç'),
                  ),
                  TextButton(
                    onPressed: () => disconnectHealthFlow(context),
                    child: const Text('Bağlantıyı kes'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------
// Ana sayfa: bugünkü adım
// ----------------------------------------------------------------------

class StepsTodayCard extends StatelessWidget {
  const StepsTodayCard({super.key, required this.steps});

  final int steps;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    // Varsayılan 8.000: 10.000 bir pazarlama sayısı; araştırmalar sağlık
    // faydasının büyük kısmının 7-8 bin civarında oluştuğunu gösteriyor.
    final dailyStepGoal = AppScope.of(context).dailyStepGoal;
    final progress = (steps / dailyStepGoal).clamp(0.0, 1.0);
    final done = steps >= dailyStepGoal;
    final act = AppScope.of(context).todayActivity;
    final hasHours = act != null && act.totalSteps > 0;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const ActivityScreen())),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: hcColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.directions_walk_rounded,
                      color: hcColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: _stepFmt.format(steps),
                                style: t.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              TextSpan(
                                text: '  adım bugün',
                                style: t.textTheme.bodyMedium?.copyWith(
                                  color: t.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          done
                              ? 'Günlük hedef tamam 🎯'
                              : 'Hedefe ${_stepFmt.format(dailyStepGoal - steps)} adım',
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
                  Tooltip(
                    message:
                        'Health Connect: telefon, saat ve diğer uygulamalar',
                    child: Icon(
                      Icons.favorite_rounded,
                      size: 16,
                      color: hcColor.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  color: done ? AppColors.green : hcColor,
                  backgroundColor: t.colorScheme.surfaceContainerHighest,
                ),
              ),
              if (hasHours) ...[
                const SizedBox(height: 14),
                MiniHourlyBars(
                  values: [for (final v in act.hourlySteps) v.toDouble()],
                  color: hcColor,
                  nowHour: DateTime.now().hour,
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  if (hasHours)
                    Text(
                      '00',
                      style: t.textTheme.labelSmall?.copyWith(
                        color: t.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  const Spacer(),
                  Text(
                    'Saat saat gör',
                    style: t.textTheme.labelMedium?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------
// Özet ekranı: aktarım rozeti
// ----------------------------------------------------------------------

class HcSyncBadge extends StatelessWidget {
  const HcSyncBadge({super.key, required this.walk});

  final Walk walk;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (!state.healthConnected || !state.hcPermissions.write) {
      return const SizedBox.shrink();
    }
    final synced = state.isSynced(walk);
    final c = synced ? AppColors.green : Theme.of(context).hintColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            synced ? Icons.check_circle_rounded : Icons.sync_rounded,
            size: 14,
            color: c,
          ),
          const SizedBox(width: 4),
          Text(
            synced ? 'Health Connect' : 'Aktarılıyor…',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: c,
            ),
          ),
        ],
      ),
    );
  }
}
