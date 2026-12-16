import 'package:material_ui/material_ui.dart';

import '../services/calorie_calculator.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/backup_ui.dart';
import '../widgets/common.dart';
import '../widgets/detection_ui.dart';
import '../widgets/health_ui.dart';
import '../widgets/reminder_ui.dart';
import '../widgets/streak_ui.dart';
import 'onboarding_screen.dart';
import 'privacy_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = state.profile!;
    final t = Theme.of(context);
    final calc = CalorieCalculator(p);
    final bmi = calc.bmi;
    final bmiLabel = bmi < 18.5
        ? 'Zayıf'
        : bmi < 25
        ? 'Normal'
        : bmi < 30
        ? 'Fazla kilolu'
        : 'Obez';
    // 5 km/s düz yolda 1 saatlik yürüyüşün kalorisi (bilgi amaçlı)
    final kcalHourFlat = calc.totalKcal(5 / 3.6, 0, 3600);
    final kcalHourHill = calc.totalKcal(5 / 3.6, 0.08, 3600);

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Text(
            'Profil',
            style: t.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: AppColors.green,
                    child: Text(
                      p.name.isEmpty
                          ? '🚶'
                          : p.name.characters.first.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0B0D10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name.isEmpty ? 'Yürüyüşçü' : p.name,
                          style: t.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${p.age} yaş · ${p.heightCm.round()} cm · ${formatNum(p.weightKg)} kg',
                          style: TextStyle(
                            color: t.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    icon: const Icon(Icons.edit_rounded),
                    onPressed: () => _edit(context),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.45,
            children: [
              MetricTile(
                icon: Icons.monitor_weight_rounded,
                color: AppColors.time,
                value: formatNum(bmi),
                unit: bmiLabel,
                label: 'Vücut kitle indeksi',
              ),
              MetricTile(
                icon: Icons.bedtime_rounded,
                color: AppColors.speed,
                value: calc.bmrPerDay.round().toString(),
                unit: 'kcal/gün',
                label: 'Bazal metabolizma',
              ),
              MetricTile(
                icon: Icons.trending_flat_rounded,
                color: AppColors.flat,
                value: kcalHourFlat.round().toString(),
                unit: 'kcal/sa',
                label: '5 km/s düz yolda',
              ),
              MetricTile(
                icon: Icons.trending_up_rounded,
                color: AppColors.uphill,
                value: kcalHourHill.round().toString(),
                unit: 'kcal/sa',
                label: '5 km/s %8 yokuşta',
              ),
            ],
          ),
          const SizedBox(height: 16),
          const SectionTitle('Akıllı özellikler'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SmartToggle(
                  icon: Icons.sensors_rounded,
                  color: AppColors.green,
                  title: 'Yürüyüşü algıla',
                  badge: 'YENİ',
                  subtitle:
                      'Kaydı başlatmayı unutursan birkaç dakika içinde bildirim '
                      'gönderir. Konum kullanmaz.',
                  value: state.walkDetection,
                  onChanged: (v) => v
                      ? enableWalkDetectionFlow(context)
                      : disableWalkDetection(context),
                ),
                Divider(height: 1, color: t.colorScheme.outlineVariant),
                SmartToggle(
                  icon: Icons.motion_photos_paused_rounded,
                  color: const Color(0xFFF5A524),
                  title: 'Otomatik duraklat',
                  subtitle:
                      '20 sn hareketsiz kalınca süre ve kalori durur, '
                      'yürüyünce kendiliğinden devam eder.',
                  value: state.autoPause,
                  onChanged: state.setAutoPause,
                ),
                Divider(height: 1, color: t.colorScheme.outlineVariant),
                SmartToggle(
                  icon: Icons.flag_circle_rounded,
                  color: AppColors.uphill,
                  title: 'Otomatik bitir',
                  subtitle:
                      '3 dk durursan "bitireyim mi?" diye sorar; cevap vermezsen '
                      '10. dakikada yürüyüşü kaydeder.',
                  value: state.autoFinish,
                  onChanged: state.setAutoFinish,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionTitle('Seri 🔥'),
          const StreakSettingsCard(),
          if (Theme.of(context).platform == TargetPlatform.android) ...[
            const SizedBox(height: 20),
            const SectionTitle('Hatırlatmalar 🔔'),
            const RemindersCard(),
            const SizedBox(height: 20),
            const SectionTitle('Bağlantılar'),
            const HealthConnectCard(),
            const SizedBox(height: 20),
            const SectionTitle('Yedekleme'),
            const BackupCard(),
          ],
          const SizedBox(height: 20),
          const SectionTitle('Tema'),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(
                value: ThemeMode.light,
                icon: Icon(Icons.light_mode_rounded),
                label: Text('Açık'),
              ),
              ButtonSegment(
                value: ThemeMode.system,
                icon: Icon(Icons.brightness_auto_rounded),
                label: Text('Sistem'),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                icon: Icon(Icons.dark_mode_rounded),
                label: Text('Koyu'),
              ),
            ],
            selected: {state.themeMode},
            onSelectionChanged: (s) => state.setThemeMode(s.first),
          ),
          const SizedBox(height: 20),
          const SectionTitle('Kalori nasıl hesaplanıyor?'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '• Dinlenme metabolizman Mifflin-St Jeor formülüyle (boy, kilo, '
                'yaş, cinsiyet) hesaplanır.\n'
                '• Her saniye anlık hızın ve yolun eğimi ACSM yürüme denklemine '
                'girer: yokuş yukarı çıktıkça kalori hızla artar.\n'
                '• Yokuş aşağıda Minetti araştırmasındaki eğim-enerji eğrisi '
                'kullanılır (hafif iniş daha az, çok dik iniş frenleme yüzünden '
                'tekrar daha fazla yakar).\n'
                '• 8 km/s üstünde koşu denklemine geçilir.\n'
                '• Eğim; telefonunda barometre varsa basınç sensöründen, yoksa '
                'GPS yüksekliğinden hesaplanır.',
                style: t.textTheme.bodyMedium?.copyWith(height: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: TextButton.icon(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const PrivacyScreen())),
              icon: const Icon(Icons.shield_outlined, size: 18),
              label: const Text('Gizlilik'),
            ),
          ),
          Center(
            child: Text(
              'Patika v1.0 · Harita © OpenStreetMap katkıcıları',
              style: t.textTheme.labelSmall?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _edit(BuildContext context) {
    final state = AppScope.read(context);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (c) => Scaffold(
          appBar: AppBar(title: const Text('Profili düzenle')),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              ProfileForm(
                initial: state.profile,
                submitLabel: 'Kaydet',
                onSubmit: (p) {
                  state.setProfile(p);
                  Navigator.of(c).pop();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
