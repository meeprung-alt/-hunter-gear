import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/health_summary.dart';
import '../../data/models/health_models.dart';
import '../../providers.dart';

enum _Range {
  day('วัน', 1),
  week('สัปดาห์', 7),
  month('เดือน', 30);

  const _Range(this.label, this.days);
  final String label;
  final int days;
}

class MetricDetailScreen extends ConsumerStatefulWidget {
  const MetricDetailScreen({super.key, required this.type});
  final MetricType type;

  @override
  ConsumerState<MetricDetailScreen> createState() => _MetricDetailScreenState();
}

class _MetricDetailScreenState extends ConsumerState<MetricDetailScreen> {
  late _Range _range = _hasIntraday ? _Range.day : _Range.week;
  late Future<_ChartData> _future = _load();

  bool get _hasIntraday => widget.type != MetricType.steps && widget.type != MetricType.sleep;

  Future<_ChartData> _load() async {
    final repo = await ref.read(repositoryProvider.future);
    final profile = ref.read(profileProvider);
    if (_range == _Range.day) {
      final samples = await repo.intraday(widget.type, DateTime.now());
      return _ChartData(samples: samples, days: const []);
    }
    final days = await repo.daySummaries(_range.days, profile);
    return _ChartData(samples: const [], days: days);
  }

  void _setRange(_Range r) => setState(() {
    _range = r;
    _future = _load();
  });

  void _askAi() {
    final t = widget.type;
    ref
        .read(chatProvider.notifier)
        .send('ช่วยวิเคราะห์ "${t.label}" ของฉันในช่วง 7 วันที่ผ่านมา มีอะไรน่าสังเกต และควรปรับอะไรบ้าง?');
    ref.read(tabProvider.notifier).go(TabNotifier.coach);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.type;
    final c = context.colors;
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: FutureBuilder<_ChartData>(
            future: _future,
            builder: (context, snap) {
              final data = snap.data;
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      GradientIcon(icon: t.icon, colors: t.gradient, size: 34),
                      const SizedBox(width: 10),
                      Text(t.label, style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<_Range>(
                    segments: [
                      for (final r in _Range.values)
                        if (r != _Range.day || _hasIntraday) ButtonSegment(value: r, label: Text(r.label)),
                    ],
                    selected: {_range},
                    onSelectionChanged: (s) => _setRange(s.first),
                    showSelectedIcon: false,
                  ),
                  const SizedBox(height: 16),
                  GlassCard(
                    tint: t.color,
                    padding: const EdgeInsets.fromLTRB(8, 20, 16, 8),
                    child: SizedBox(
                      height: 240,
                      child: data == null
                          ? const Center(child: CircularProgressIndicator())
                          : _Chart(type: t, range: _range, data: data),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (data != null) _StatsRow(type: t, data: data),
                  if (t == MetricType.sleep && data != null && data.days.any((d) => d.sleep != null)) ...[
                    const SectionTitle('รายละเอียดแต่ละคืน'),
                    for (final d in data.days.reversed.where((d) => d.sleep != null).take(7))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GlassCard(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(child: Text(_thaiDate(d.date), style: context.text.labelLarge)),
                                  Text('${d.sleep!.hours.toStringAsFixed(1)} ชม.', style: numberStyle(16)),
                                ],
                              ),
                              const SizedBox(height: 8),
                              SleepStageBar(session: d.sleep!, height: 10),
                            ],
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 8),
                  GlassCard(
                    padding: const EdgeInsets.all(14),
                    child: Text(_explain(t), style: context.text.bodySmall?.copyWith(color: c.muted, height: 1.5)),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _askAi,
                    icon: const Icon(Icons.auto_awesome),
                    label: Text('ถาม AI เกี่ยวกับ${t.label}'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  static String _explain(MetricType t) => switch (t) {
    MetricType.heartRate =>
      'อัตราการเต้นหัวใจขณะพักของผู้ใหญ่ทั่วไปอยู่ราว 60–100 ครั้ง/นาที ค่าที่ต่ำลงอย่างต่อเนื่องมักสะท้อนความฟิตที่ดีขึ้น '
          'ถ้าสูงกว่าปกติของตัวเองหลายวัน อาจมาจากพักผ่อนไม่พอ ความเครียด หรือเริ่มไม่สบาย',
    MetricType.spo2 => 'ค่าออกซิเจนในเลือดปกติประมาณ 95–100% ถ้าต่ำกว่า 92% ซ้ำ ๆ หรือมีอาการเหนื่อยหอบ ควรปรึกษาแพทย์',
    MetricType.bloodPressure =>
      'ค่าที่เหมาะสมคือต่ำกว่า 120/80 mmHg ค่าจากนาฬิกาเป็นค่าประมาณ ถ้าได้ ≥140/90 ซ้ำ ๆ ควรวัดยืนยันด้วยเครื่องวัดแบบพันแขน',
    MetricType.steps =>
      'การเดิน 7,000–10,000 ก้าวต่อวันสัมพันธ์กับสุขภาพหัวใจที่ดีขึ้น เริ่มจากเพิ่มทีละ 1,000 ก้าวก็ได้',
    MetricType.sleep =>
      'ผู้ใหญ่ควรนอน 7–9 ชั่วโมง ช่วงหลับลึกราว 15–25% ช่วยให้ร่างกายฟื้นตัว การนอนและตื่นเวลาเดิมทุกวันช่วยได้มาก',
    MetricType.temperature =>
      'อุณหภูมิจากนาฬิกาวัดที่ผิวข้อมือ จึงอาจต่างจากปรอทวัดไข้ ให้ดูแนวโน้มเทียบกับค่าปกติของตัวเอง',
    MetricType.hrv =>
      'HRV คือความแปรปรวนของจังหวะหัวใจ ยิ่งสูง (เทียบกับค่าปกติของตัวเอง) ยิ่งบ่งบอกว่าร่างกายฟื้นตัวดี ถ้าลดลงต่อเนื่องอาจหมายถึงล้าสะสม',
    MetricType.glucose =>
      'น้ำตาลในเลือดขณะอดอาหารปกติประมาณ 3.9–5.5 mmol/L ค่าจากสายรัดเป็นการประมาณด้วยแสง (PPG) ไม่ใช่การเจาะเลือด '
          'ใช้ดูแนวโน้มเท่านั้น ถ้าสงสัยเบาหวานให้ตรวจยืนยันด้วยเครื่องตรวจน้ำตาลหรือที่โรงพยาบาล',
    MetricType.met =>
      'MET คือความหนักของกิจกรรมเทียบกับการนั่งพัก (1 MET) ต่ำกว่า 3 = เบา, 3–6 = ปานกลาง, มากกว่า 6 = หนัก '
          'องค์การอนามัยโลกแนะนำกิจกรรมระดับปานกลางรวม 150 นาทีต่อสัปดาห์',
    MetricType.respiration => 'อัตราการหายใจขณะพักของผู้ใหญ่ปกติประมาณ 12–20 ครั้งต่อนาที',
    MetricType.stress =>
      'ดัชนีความเครียด 0–100 คำนวณจาก HRV และชีพจร ต่ำกว่า 30 = ผ่อนคลาย, 30–60 = ปกติ, สูงกว่า 60 = ควรหาเวลาพัก',
  };
}

String _thaiDate(DateTime d) {
  const months = ['ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'];
  return '${d.day} ${months[d.month - 1]}';
}

class _ChartData {
  const _ChartData({required this.samples, required this.days});
  final List<HealthSample> samples;
  final List<DaySummary> days;
}

class _Chart extends StatelessWidget {
  const _Chart({required this.type, required this.range, required this.data});
  final MetricType type;
  final _Range range;
  final _ChartData data;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final labelStyle = context.text.labelSmall?.copyWith(color: c.muted);

    if (range == _Range.day) {
      if (data.samples.isEmpty) return _empty(context);
      final spots = [for (final s in data.samples) FlSpot(s.time.hour + s.time.minute / 60, s.value)];
      final spots2 = type == MetricType.bloodPressure
          ? [
              for (final s in data.samples)
                if (s.value2 != null) FlSpot(s.time.hour + s.time.minute / 60, s.value2!),
            ]
          : <FlSpot>[];
      final all = [...spots, ...spots2].map((s) => s.y);
      return LineChart(
        LineChartData(
          minX: 0,
          maxX: 24,
          minY: (all.reduce(min) * 0.95).floorToDouble(),
          maxY: (all.reduce(max) * 1.05).ceilToDouble(),
          gridData: _grid(c),
          borderData: FlBorderData(show: false),
          titlesData: _titles(labelStyle, bottom: (v) => v % 6 == 0 ? '${v.toInt()}:00' : '', interval: 6),
          lineBarsData: [
            _line(spots, type.gradient),
            if (spots2.isNotEmpty) _line(spots2, [Colors.white70, Colors.white38]),
          ],
        ),
      );
    }

    final days = data.days;
    final values = days.map((d) => d.valueOf(type)).toList();
    if (values.every((v) => v == null)) return _empty(context);

    String bottom(double v) {
      final i = v.toInt();
      if (i < 0 || i >= days.length) return '';
      final step = range == _Range.month ? 7 : 1;
      if ((days.length - 1 - i) % step != 0) return '';
      return range == _Range.week ? _weekday(days[i].date) : '${days[i].date.day}';
    }

    if (type == MetricType.sleep) {
      final maxY = days.map((d) => d.sleep?.hours ?? 0).fold(8.0, max) + 1;
      return BarChart(
        BarChartData(
          maxY: maxY.ceilToDouble(),
          gridData: _grid(c),
          borderData: FlBorderData(show: false),
          titlesData: _titles(labelStyle, bottom: bottom),
          barGroups: [
            for (var i = 0; i < days.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: days[i].sleep?.hours ?? 0,
                    width: range == _Range.month ? 6 : 16,
                    borderRadius: BorderRadius.circular(4),
                    rodStackItems: days[i].sleep == null
                        ? []
                        : [
                            BarChartRodStackItem(0, days[i].sleep!.deepMinutes / 60, SleepStageBar.deep),
                            BarChartRodStackItem(
                              days[i].sleep!.deepMinutes / 60,
                              days[i].sleep!.hours,
                              SleepStageBar.light,
                            ),
                          ],
                  ),
                ],
              ),
          ],
        ),
      );
    }

    if (type == MetricType.steps) {
      return BarChart(
        BarChartData(
          gridData: _grid(c),
          borderData: FlBorderData(show: false),
          titlesData: _titles(labelStyle, bottom: bottom),
          barGroups: [
            for (var i = 0; i < days.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: (days[i].steps ?? 0).toDouble(),
                    width: range == _Range.month ? 6 : 16,
                    borderRadius: BorderRadius.circular(4),
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: type.gradient.reversed.toList(),
                    ),
                  ),
                ],
              ),
          ],
        ),
      );
    }

    final spots = [
      for (var i = 0; i < days.length; i++)
        if (values[i] != null) FlSpot(i.toDouble(), values[i]!),
    ];
    final spots2 = type == MetricType.bloodPressure
        ? [
            for (var i = 0; i < days.length; i++)
              if (days[i].diastolic != null) FlSpot(i.toDouble(), days[i].diastolic!),
          ]
        : <FlSpot>[];
    final all = [...spots, ...spots2].map((s) => s.y);
    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (days.length - 1).toDouble(),
        minY: (all.reduce(min) * 0.95).floorToDouble(),
        maxY: (all.reduce(max) * 1.05).ceilToDouble(),
        gridData: _grid(c),
        borderData: FlBorderData(show: false),
        titlesData: _titles(labelStyle, bottom: bottom),
        lineBarsData: [
          _line(spots, type.gradient, dots: range == _Range.week),
          if (spots2.isNotEmpty) _line(spots2, [Colors.white70, Colors.white38], dots: range == _Range.week),
        ],
      ),
    );
  }

  static String _weekday(DateTime d) => const ['จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส', 'อา'][d.weekday - 1];

  Widget _empty(BuildContext context) => Center(
    child: Text('ยังไม่มีข้อมูลในช่วงนี้', style: context.text.bodyMedium?.copyWith(color: context.colors.muted)),
  );

  FlGridData _grid(AppColors c) =>
      FlGridData(drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: c.cardBorder, strokeWidth: 1));

  FlTitlesData _titles(TextStyle? style, {required String Function(double) bottom, double? interval}) => FlTitlesData(
    topTitles: const AxisTitles(),
    rightTitles: const AxisTitles(),
    leftTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 40,
        getTitlesWidget: (v, meta) =>
            v == meta.max || v == meta.min ? const SizedBox.shrink() : Text(meta.formattedValue, style: style),
      ),
    ),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 26,
        interval: interval ?? 1,
        getTitlesWidget: (v, _) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(bottom(v), style: style),
        ),
      ),
    ),
  );

  LineChartBarData _line(List<FlSpot> spots, List<Color> colors, {bool dots = false}) => LineChartBarData(
    spots: spots,
    isCurved: true,
    curveSmoothness: 0.25,
    preventCurveOverShooting: true,
    barWidth: 3,
    gradient: LinearGradient(colors: colors),
    dotData: FlDotData(show: dots),
    belowBarData: BarAreaData(
      show: true,
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [colors.first.withValues(alpha: 0.28), colors.first.withValues(alpha: 0)],
      ),
    ),
  );
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.type, required this.data});
  final MetricType type;
  final _ChartData data;

  @override
  Widget build(BuildContext context) {
    final values = data.samples.isNotEmpty
        ? data.samples.map((s) => s.value).toList()
        : data.days.map((d) => d.valueOf(type)).whereType<double>().toList();
    if (values.isEmpty) return const SizedBox.shrink();
    final digits = type == MetricType.temperature || type == MetricType.sleep ? 1 : 0;
    String f(double v) => v.toStringAsFixed(digits);
    Widget stat(String label, String value) => Expanded(
      child: GlassCard(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        child: Column(
          children: [
            Text(label, style: context.text.labelSmall?.copyWith(color: context.colors.muted)),
            const SizedBox(height: 6),
            Text(value, style: numberStyle(20)),
          ],
        ),
      ),
    );
    return Row(
      children: [
        stat('เฉลี่ย', f(mean(values)!)),
        const SizedBox(width: 8),
        stat('ต่ำสุด', f(values.reduce(min))),
        const SizedBox(width: 8),
        stat('สูงสุด', f(values.reduce(max))),
      ],
    );
  }
}
