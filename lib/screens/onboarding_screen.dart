import 'package:material_ui/material_ui.dart';

import '../models/user_profile.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/backup_ui.dart';

/// İlk açılış: kalori hesabı için gereken bilgileri toplar.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: AppColors.brandGradient,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.directions_walk_rounded,
                  size: 36,
                  color: Color(0xFF0B0D10),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Patika\'ya hoş geldin! 👋',
              style: t.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Kalorini doğru hesaplayabilmem için seni biraz tanımam lazım. '
              'Bu bilgiler sadece telefonunda saklanır.',
              style: t.textTheme.bodyLarge?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
              ),
            ),
            if (Theme.of(context).platform == TargetPlatform.android) ...[
              const SizedBox(height: 20),
              const RestoreOnboardingTile(),
            ],
            const SizedBox(height: 28),
            ProfileForm(
              submitLabel: 'Hadi başlayalım',
              onSubmit: (p) => AppScope.read(context).setProfile(p),
            ),
          ],
        ),
      ),
    );
  }
}

/// Profil bilgisi formu (ilk açılış ve profil düzenleme ortak kullanır).
class ProfileForm extends StatefulWidget {
  const ProfileForm({
    super.key,
    this.initial,
    required this.onSubmit,
    required this.submitLabel,
  });

  final UserProfile? initial;
  final ValueChanged<UserProfile> onSubmit;
  final String submitLabel;

  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _age = TextEditingController(
    text: widget.initial?.age.toString() ?? '',
  );
  late final _height = TextEditingController(
    text: widget.initial?.heightCm.round().toString() ?? '',
  );
  late final _weight = TextEditingController(
    text: widget.initial?.weightKg.toString().replaceAll('.0', '') ?? '',
  );
  late Sex _sex = widget.initial?.sex ?? Sex.male;
  late double _goal = widget.initial?.dailyGoalKm ?? 5;

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    _height.dispose();
    _weight.dispose();
    super.dispose();
  }

  double? _parse(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

  String? _range(String? v, double min, double max, String unit) {
    final n = _parse(v ?? '');
    if (n == null) return 'Bir sayı gir';
    if (n < min || n > max) return '$min–$max $unit arası olmalı';
    return null;
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    widget.onSubmit(
      UserProfile(
        name: _name.text.trim(),
        sex: _sex,
        age: _parse(_age.text)!.round(),
        heightCm: _parse(_height.text)!,
        weightKg: _parse(_weight.text)!,
        dailyGoalKm: _goal,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Adın (isteğe bağlı)',
              prefixIcon: Icon(Icons.person_rounded),
            ),
          ),
          const SizedBox(height: 16),
          Text('Cinsiyet', style: t.textTheme.labelLarge),
          const SizedBox(height: 8),
          SegmentedButton<Sex>(
            segments: const [
              ButtonSegment(
                value: Sex.male,
                label: Text('Erkek'),
                icon: Icon(Icons.male_rounded),
              ),
              ButtonSegment(
                value: Sex.female,
                label: Text('Kadın'),
                icon: Icon(Icons.female_rounded),
              ),
            ],
            selected: {_sex},
            onSelectionChanged: (s) => setState(() => _sex = s.first),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _age,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Yaş',
                    suffixText: 'yıl',
                  ),
                  validator: (v) => _range(v, 10, 100, 'yıl'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _height,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Boy',
                    suffixText: 'cm',
                  ),
                  validator: (v) => _range(v, 100, 230, 'cm'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _weight,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Kilo',
                    suffixText: 'kg',
                  ),
                  validator: (v) => _range(v, 30, 250, 'kg'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Text('Günlük hedef', style: t.textTheme.labelLarge),
              const Spacer(),
              Text(
                '${_goal.toStringAsFixed(1).replaceAll('.', ',')} km',
                style: t.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: t.colorScheme.primary,
                ),
              ),
            ],
          ),
          Slider(
            value: _goal,
            min: 1,
            max: 20,
            divisions: 38,
            onChanged: (v) => setState(() => _goal = v),
          ),
          Text(
            'İpucu: Günde ~6-7 km ≈ 8.000-10.000 adım. Yeni başlıyorsan 3 km ile başla.',
            style: t.textTheme.bodySmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 28),
          FilledButton(onPressed: _submit, child: Text(widget.submitLabel)),
        ],
      ),
    );
  }
}
