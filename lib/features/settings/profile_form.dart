import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/health_models.dart';

/// ฟอร์มข้อมูลส่วนตัว (ใช้ทั้งใน onboarding และหน้าตั้งค่า)
class ProfileForm extends StatefulWidget {
  const ProfileForm({super.key, required this.initial, required this.onChanged});
  final UserProfile initial;
  final ValueChanged<UserProfile> onChanged;

  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  late UserProfile _p = widget.initial;
  late final _name = TextEditingController(text: widget.initial.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _set(UserProfile p) {
    setState(() => _p = p);
    widget.onChanged(p);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget slider(String label, String value, double v, double min, double max, int div, ValueChanged<double> f) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(label, style: context.text.labelLarge?.copyWith(color: c.muted)),
                const Spacer(),
                Text(value, style: numberStyle(18)),
              ],
            ),
            Slider(value: v.clamp(min, max), min: min, max: max, divisions: div, onChanged: f),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'ชื่อเล่น'),
          onChanged: (v) => _set(_p.copyWith(name: v.trim())),
        ),
        const SizedBox(height: 16),
        SegmentedButton<Sex>(
          segments: const [
            ButtonSegment(value: Sex.male, label: Text('ชาย'), icon: Icon(Icons.male_rounded)),
            ButtonSegment(value: Sex.female, label: Text('หญิง'), icon: Icon(Icons.female_rounded)),
          ],
          selected: {_p.sex},
          onSelectionChanged: (s) => _set(_p.copyWith(sex: s.first)),
        ),
        const SizedBox(height: 12),
        slider('อายุ', '${_p.age} ปี', _p.age.toDouble(), 10, 90, 80, (v) => _set(_p.copyWith(age: v.round()))),
        slider(
          'ส่วนสูง',
          '${_p.heightCm} ซม.',
          _p.heightCm.toDouble(),
          120,
          210,
          90,
          (v) => _set(_p.copyWith(heightCm: v.round())),
        ),
        slider(
          'น้ำหนัก',
          '${_p.weightKg} กก.',
          _p.weightKg.toDouble(),
          30,
          150,
          120,
          (v) => _set(_p.copyWith(weightKg: v.round())),
        ),
        slider(
          'เป้าหมายก้าวเดิน',
          '${_p.stepGoal}',
          _p.stepGoal.toDouble(),
          2000,
          20000,
          36,
          (v) => _set(_p.copyWith(stepGoal: (v / 500).round() * 500)),
        ),
        slider(
          'เป้าหมายการนอน',
          '${_p.sleepGoalHours.toStringAsFixed(1)} ชม.',
          _p.sleepGoalHours,
          5,
          10,
          10,
          (v) => _set(_p.copyWith(sleepGoalHours: v)),
        ),
      ],
    );
  }
}
