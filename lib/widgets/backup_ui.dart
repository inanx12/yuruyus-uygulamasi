import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../services/backup.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'detection_ui.dart';

const backupColor = Color(0xFF14B8A6); // turkuaz

void _snack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
  );
}

String _ago(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'az önce';
  if (diff.inHours < 1) return '${diff.inMinutes} dk önce';
  if (diff.inDays < 1) return '${diff.inHours} sa önce';
  if (diff.inDays == 1) return 'dün';
  if (diff.inDays < 30) return '${diff.inDays} gün önce';
  return DateFormat('d MMM y', 'tr_TR').format(d);
}

// ----------------------------------------------------------------------
// Akışlar
// ----------------------------------------------------------------------

Future<void> exportBackupFlow(BuildContext context) async {
  final ok = await AppScope.read(context).exportBackup();
  if (!context.mounted || ok == null) return;
  _snack(
    context,
    ok
        ? 'Yedek kaydedildi ✓ Telefonun dışında (ör. Drive) saklaman en iyisi.'
        : 'Yedek kaydedilemedi. Başka bir konum dene.',
  );
}

/// Dosya seç → önizleme → birleştir / değiştir.
Future<void> restoreBackupFlow(BuildContext context) async {
  final state = AppScope.read(context);
  final ch = BackupChannel.instance;
  final bytes = await ch.open();
  if (!context.mounted) return;
  if (bytes == null) {
    if (ch.lastError != null) _snack(context, 'Dosya açılamadı: ${ch.lastError}');
    return;
  }
  final BackupData data;
  try {
    data = await decodeBackup(bytes);
  } on BackupException catch (e) {
    if (context.mounted) _snack(context, e.message);
    return;
  }
  if (!context.mounted) return;

  final fresh = state.profile == null || state.walks.isEmpty;
  final choice = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _RestorePreview(data: data, fresh: fresh),
  );
  if (choice == null || !context.mounted) return;
  final replace = choice;

  if (replace && !fresh) {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Her şey değiştirilsin mi?'),
        content: Text(
          'Telefondaki ${state.walks.length} yürüyüş, profilin ve ayarların '
          'yedektekilerle değiştirilecek. Bu geri alınamaz.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Değiştir'),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
  }

  // İlk açılışta geri yükleme profili de getirir; ekran HomeShell'e geçer ve
  // bu context kaybolur. Mesajı yine de gösterebilmek için önceden al.
  final messenger = ScaffoldMessenger.of(context);
  final r = await state.restoreBackup(data, replace: replace || fresh);
  final main = replace || fresh
      ? 'Geri yüklendi ✓ ${r.total} yürüyüş'
      : r.added == 0
      ? 'Yedekteki bütün yürüyüşler zaten telefonda ✓'
      : 'Birleştirildi ✓ ${r.added} yürüyüş eklendi';
  final extra = r.reEnable.isEmpty
      ? ''
      : '. ${_capitalize(r.reEnable.join(', '))} için Profil\'den yeniden '
            'izin vermelisin.';
  messenger.showSnackBar(
    SnackBar(
      content: Text(main + extra),
      behavior: SnackBarBehavior.floating,
      duration: Duration(seconds: r.reEnable.isEmpty ? 4 : 7),
    ),
  );
}

String _capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

// ----------------------------------------------------------------------
// Önizleme
// ----------------------------------------------------------------------

class _RestorePreview extends StatelessWidget {
  const _RestorePreview({required this.data, required this.fresh});
  final BackupData data;

  /// Telefonda henüz veri yok: tek seçenek "geri yükle".
  final bool fresh;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final df = DateFormat('d MMM y', 'tr_TR');
    final w = data.walks;
    final range = w.isEmpty
        ? null
        : '${df.format(w.last.startedAt)} – ${df.format(w.first.startedAt)}';
    final km = data.totalKm.toStringAsFixed(1).replaceAll('.', ',');

    Widget stat(IconData icon, Color c, String value, String label) =>
        Expanded(
          child: Column(
            children: [
              Icon(icon, color: c),
              const SizedBox(height: 4),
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
        );

    Widget option({
      required IconData icon,
      required String title,
      required String body,
      required bool value,
      bool primary = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: primary
            ? backupColor.withValues(alpha: 0.12)
            : t.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.pop(context, value),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(icon, color: primary ? backupColor : null),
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
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: backupColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.settings_backup_restore_rounded,
                  color: backupColor,
                  size: 34,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Yedek bulundu',
              textAlign: TextAlign.center,
              style: t.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            Text(
              '${DateFormat('d MMMM y, HH:mm', 'tr_TR').format(data.createdAt)}'
              '${data.profile?.name.isNotEmpty == true ? ' · ${data.profile!.name}' : ''}',
              textAlign: TextAlign.center,
              style: TextStyle(color: t.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                stat(
                  Icons.directions_walk_rounded,
                  AppColors.green,
                  '${w.length}',
                  'yürüyüş',
                ),
                stat(Icons.route_rounded, AppColors.speed, km, 'km'),
                stat(
                  Icons.local_fire_department_rounded,
                  AppColors.kcal,
                  '${data.ledger?.streak ?? 0}',
                  'günlük seri',
                ),
              ],
            ),
            if (range != null) ...[
              const SizedBox(height: 10),
              Text(
                range,
                textAlign: TextAlign.center,
                style: t.textTheme.bodySmall?.copyWith(
                  color: t.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (data.skippedWalks > 0) ...[
              const SizedBox(height: 8),
              Text(
                '${data.skippedWalks} yürüyüş bozuk olduğu için atlanacak.',
                textAlign: TextAlign.center,
                style: t.textTheme.bodySmall?.copyWith(color: AppColors.kcal),
              ),
            ],
            const SizedBox(height: 20),
            if (fresh)
              GradientButton(
                icon: Icons.download_done_rounded,
                label: 'Geri yükle',
                onTap: () => Navigator.pop(context, true),
              )
            else ...[
              option(
                icon: Icons.merge_rounded,
                title: 'Birleştir (önerilen)',
                body:
                    'Telefondaki her şey kalır; yedekte olup burada olmayan '
                    'yürüyüşler eklenir. Aynı yürüyüş iki kez eklenmez.',
                value: false,
                primary: true,
              ),
              option(
                icon: Icons.swap_horiz_rounded,
                title: 'Yedekle değiştir',
                body:
                    'Yürüyüşler, profil, ayarlar ve seri tamamen yedektekiyle '
                    'değiştirilir.',
                value: true,
              ),
            ],
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Vazgeç'),
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------
// Profil: yedekleme kartı
// ----------------------------------------------------------------------

class BackupCard extends StatelessWidget {
  const BackupCard({super.key});

  Future<void> _toggleAuto(BuildContext context, bool on) async {
    final s = AppScope.read(context);
    if (!on) {
      await s.disableAutoBackup();
      return;
    }
    final ok = await s.enableAutoBackup();
    if (!context.mounted || ok == null) return;
    _snack(
      context,
      ok
          ? 'Otomatik yedek açıldı ✓ İlk yedek "${s.autoBackupFolder}" '
                'klasörüne yazıldı.'
          : 'Klasöre yazılamadı: ${s.autoBackupError}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = AppScope.of(context);
    final last = s.lastBackupAt;
    final auto = s.autoBackupUri != null;
    final stale =
        last == null || DateTime.now().difference(last).inDays >= 14;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: backupColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.cloud_done_rounded,
                    color: backupColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Yedekle ve geri yükle',
                        style: t.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        last == null
                            ? 'Henüz yedek yok. ${s.walks.length} yürüyüşün '
                                  'yalnızca bu telefonda.'
                            : 'Son yedek: ${_ago(last)}',
                        style: t.textTheme.bodySmall?.copyWith(
                          color: stale && s.walks.isNotEmpty
                              ? AppColors.kcal
                              : t.colorScheme.onSurfaceVariant,
                          fontWeight: stale && s.walks.isNotEmpty
                              ? FontWeight.w700
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => exportBackupFlow(context),
                    icon: const Icon(Icons.save_alt_rounded, size: 18),
                    label: const Text('Yedekle'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                    ),
                    onPressed: () => restoreBackupFlow(context),
                    icon: const Icon(Icons.restore_rounded, size: 18),
                    label: const Text('Geri yükle'),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Text(
              'Yedek tek bir .json dosyası. Google Drive\'a ya da bilgisayarına '
              'kaydet; telefon kaybolsa bile verilerin kalır.',
              style: t.textTheme.bodySmall?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ),
          Divider(height: 1, color: t.colorScheme.outlineVariant),
          SmartToggle(
            icon: Icons.folder_special_rounded,
            color: backupColor,
            title: 'Otomatik yedek',
            subtitle: auto
                ? 'Her yürüyüşten sonra "${s.autoBackupFolder}" klasörüne '
                      'yazılır. Uygulamayı silsen bile dosya kalır.'
                : 'Her yürüyüşten sonra seçtiğin klasöre kendiliğinden '
                      'yedek alır. Uygulamayı silsen bile dosya kalır.',
            value: auto,
            onChanged: (v) => _toggleAuto(context, v),
          ),
          if (auto && s.autoBackupError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: AppColors.uphill,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Son otomatik yedek yazılamadı. Klasörü yeniden seç.',
                      style: t.textTheme.bodySmall?.copyWith(
                        color: AppColors.uphill,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _toggleAuto(context, true),
                    child: const Text('Seç'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// İlk açılışta: daha önce Patika kullananlar için.
class RestoreOnboardingTile extends StatelessWidget {
  const RestoreOnboardingTile({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Material(
      color: backupColor.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => restoreBackupFlow(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(
                Icons.settings_backup_restore_rounded,
                color: backupColor,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Daha önce Patika kullandın mı?',
                      style: t.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Yedeğinden geri yükle; profilin ve yürüyüşlerin gelsin.',
                      style: t.textTheme.bodySmall?.copyWith(
                        color: t.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
