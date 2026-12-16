import 'package:material_ui/material_ui.dart';

import '../services/native_bridge.dart';
import '../services/reminders.dart';
import '../state/app_state.dart';
import 'detection_ui.dart';

const reminderColor = Color(0xFFA78BFA); // mor

void _snack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
  );
}

/// Profil › Hatırlatmalar.
class RemindersCard extends StatelessWidget {
  const RemindersCard({super.key});

  Future<void> _toggle(BuildContext context, bool v) async {
    final s = AppScope.read(context);
    if (v) {
      final err = await NativeBridge.instance.requestNotificationPermission();
      if (err != null) {
        if (context.mounted) _snack(context, err);
        return;
      }
      if (s.reminders.isEmpty) await s.addReminder();
    }
    await s.setRemindersOn(v);
  }

  Future<void> _test(BuildContext context) async {
    final err = await NativeBridge.instance.requestNotificationPermission();
    if (!context.mounted) return;
    if (err != null) return _snack(context, err);
    final r = await NativeBridge.instance.testReminder();
    if (!context.mounted) return;
    _snack(context, switch (r) {
      null => 'Gönderilemedi. Bildirim izni açık mı?',
      'done' => 'Bugünkü hedefin tamam ✅ Gerçek hatırlatmalar bugün susar 🤫',
      _ => 'Gönderildi, bildirim paneline bak 👀',
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = AppScope.of(context);
    final divider = Divider(height: 1, color: t.colorScheme.outlineVariant);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SmartToggle(
            icon: Icons.notifications_active_rounded,
            color: reminderColor,
            title: 'Yürüyüş hatırlatmaları',
            subtitle:
                'Seçtiğin saatlerde, o günkü durumuna göre yazılmış samimi bir '
                'dürtme. Hedefin tamamsa ya da yürüyorsan susarım.',
            value: s.remindersOn,
            onChanged: (v) => _toggle(context, v),
          ),
          if (s.remindersOn) ...[
            divider,
            for (var i = 0; i < s.reminders.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: t.colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
              _SlotTile(index: i, slot: s.reminders[i]),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 16, 4),
              child: Row(
                children: [
                  if (s.reminders.length < AppState.maxReminders)
                    TextButton.icon(
                      onPressed: s.addReminder,
                      icon: const Icon(Icons.add_alarm_rounded, size: 18),
                      label: Text(
                        'Saat ekle (${s.reminders.length}/${AppState.maxReminders})',
                      ),
                    ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => _test(context),
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: const Text('Örnek gönder'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 16,
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Mesajlar serine, hedefe ne kadar kaldığına ve kendi '
                      'yürüme hızına göre değişir. Yürüyüşten hemen sonra ve '
                      'üst üste (90 dk içinde) bildirim göndermem.',
                      style: t.textTheme.bodySmall?.copyWith(
                        color: t.colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SlotTile extends StatelessWidget {
  const _SlotTile({required this.index, required this.slot});
  final int index;
  final ReminderSlot slot;

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: slot.hour, minute: slot.minute),
      helpText: 'Hatırlatma saati',
    );
    if (picked == null || !context.mounted) return;
    await AppScope.read(context).updateReminder(
      index,
      slot.copyWith(hour: picked.hour, minute: picked.minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = AppScope.read(context);
    final off = slot.days & ReminderSlot.allDays == 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _pickTime(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        slot.time,
                        style: t.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: off ? t.colorScheme.onSurfaceVariant : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        slot.daysText,
                        style: t.textTheme.bodySmall?.copyWith(
                          color: off
                              ? t.colorScheme.error
                              : t.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Saati değiştir',
                onPressed: () => _pickTime(context),
                icon: const Icon(Icons.schedule_rounded, size: 20),
              ),
              IconButton(
                tooltip: 'Sil',
                onPressed: () => s.removeReminder(index),
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var d = 1; d <= 7; d++) ...[
                if (d > 1) const SizedBox(width: 6),
                _DayChip(
                  label: ReminderSlot.dayLabels[d - 1],
                  selected: slot.activeOn(d),
                  onTap: () => s.updateReminder(index, slot.toggleDay(d)),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected
                ? reminderColor.withValues(alpha: 0.22)
                : Colors.transparent,
            border: Border.all(
              color: selected ? reminderColor : t.colorScheme.outlineVariant,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Text(
            label,
            style: t.textTheme.labelMedium?.copyWith(
              fontWeight: selected ? FontWeight.w900 : FontWeight.w500,
              color: selected ? null : t.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
