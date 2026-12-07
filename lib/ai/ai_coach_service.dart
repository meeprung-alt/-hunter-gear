import 'claude_client.dart';

/// บทบาทและกติกาของ AI Coach (คงที่ — ใส่ cache_control ไว้)
const _coachPrompt = '''
คุณคือ "Hunter Coach" โค้ชสุขภาพส่วนตัวในแอป Hunter Gear ซึ่งอ่านข้อมูลจากนาฬิกาอัจฉริยะของผู้ใช้
(อัตราการเต้นหัวใจ, SpO2, ความดัน, HRV, ความเครียด, อุณหภูมิ, การนอน, ก้าวเดิน)

วิธีทำงาน:
- ตอบเป็นภาษาไทยที่เป็นกันเอง กระชับ อ่านง่ายบนมือถือ ถ้าผู้ใช้ถามเป็นภาษาอื่นให้ตอบภาษานั้น
- อ้างอิงตัวเลขจริงจากข้อมูลของผู้ใช้เสมอ เปรียบเทียบกับค่าเฉลี่ยของเขาเองและช่วงปกติทั่วไป
- ให้คำแนะนำที่ทำได้จริงวันนี้ (การนอน การออกกำลัง การพักฟื้น อาหาร น้ำ การจัดการความเครียด)
- ใช้ markdown แบบง่าย: **ตัวหนา**, หัวข้อ ###, และ bullet "- " เท่านั้น
- ถ้าข้อมูลไม่พอให้บอกตรง ๆ ว่าขาดอะไร และแนะนำให้วัดหรือ sync เพิ่ม

ข้อจำกัดด้านความปลอดภัย:
- คุณไม่ใช่แพทย์และไม่วินิจฉัยโรค ค่าจากนาฬิกาข้อมือเป็นค่าประมาณ ไม่ใช่อุปกรณ์การแพทย์
- ถ้าพบค่าที่น่ากังวล (เช่น SpO2 ต่ำกว่า 92% ต่อเนื่อง, ความดันตัวบน ≥ 140 หรือตัวล่าง ≥ 90 ซ้ำ ๆ,
  HR พักสูงกว่า 100 หรือต่ำกว่า 45 โดยไม่ใช่นักกีฬา) ให้แนะนำให้ปรึกษาแพทย์อย่างสุภาพ
- ถ้าผู้ใช้เล่าอาการฉุกเฉิน (เจ็บหน้าอก หายใจลำบาก หน้ามืดหมดสติ แขนขาอ่อนแรงเฉียบพลัน)
  ให้บอกให้โทร 1669 หรือไปโรงพยาบาลทันที ก่อนเรื่องอื่น
''';

const insightSchema = <String, Object?>{
  'type': 'object',
  'additionalProperties': false,
  'required': ['headline', 'summary', 'highlights', 'recommendations', 'warnings', 'focus_metric'],
  'properties': {
    'headline': {'type': 'string', 'description': 'หัวข้อสั้น ๆ ไม่เกิน 8 คำ สรุปภาพรวมวันนี้'},
    'summary': {'type': 'string', 'description': 'สรุป 2–3 ประโยค อ้างอิงตัวเลขจริง'},
    'highlights': {
      'type': 'array',
      'description': 'สิ่งที่ดีหรือน่าสังเกต 2–4 ข้อ',
      'items': {
        'type': 'object',
        'additionalProperties': false,
        'required': ['metric', 'text', 'trend'],
        'properties': {
          'metric': {
            'type': 'string',
            'enum': ['hr', 'spo2', 'bp', 'steps', 'sleep', 'temp', 'hrv', 'stress'],
          },
          'text': {'type': 'string'},
          'trend': {
            'type': 'string',
            'enum': ['up', 'down', 'stable'],
          },
        },
      },
    },
    'recommendations': {
      'type': 'array',
      'description': 'คำแนะนำที่ทำได้วันนี้ 3 ข้อ',
      'items': {
        'type': 'object',
        'additionalProperties': false,
        'required': ['title', 'detail'],
        'properties': {
          'title': {'type': 'string'},
          'detail': {'type': 'string'},
        },
      },
    },
    'warnings': {
      'type': 'array',
      'description': 'ค่าที่ควรเฝ้าระวังหรือควรปรึกษาแพทย์ ถ้าไม่มีให้เป็น array ว่าง',
      'items': {'type': 'string'},
    },
    'focus_metric': {
      'type': 'string',
      'enum': ['hr', 'spo2', 'bp', 'steps', 'sleep', 'temp', 'hrv', 'stress'],
      'description': 'ค่าที่ผู้ใช้ควรใส่ใจที่สุดวันนี้',
    },
  },
};

class DailyInsight {
  const DailyInsight({
    required this.headline,
    required this.summary,
    required this.highlights,
    required this.recommendations,
    required this.warnings,
    required this.focusMetric,
    required this.createdAt,
  });

  final String headline;
  final String summary;
  final List<InsightHighlight> highlights;
  final List<(String title, String detail)> recommendations;
  final List<String> warnings;
  final String focusMetric;
  final DateTime createdAt;

  factory DailyInsight.fromJson(Map<String, Object?> j) => DailyInsight(
    headline: j['headline'] as String? ?? '',
    summary: j['summary'] as String? ?? '',
    highlights: [
      for (final h in (j['highlights'] as List? ?? const []).cast<Map<String, Object?>>())
        InsightHighlight(
          metric: h['metric'] as String? ?? '',
          text: h['text'] as String? ?? '',
          trend: h['trend'] as String? ?? 'stable',
        ),
    ],
    recommendations: [
      for (final r in (j['recommendations'] as List? ?? const []).cast<Map<String, Object?>>())
        (r['title'] as String? ?? '', r['detail'] as String? ?? ''),
    ],
    warnings: (j['warnings'] as List? ?? const []).cast<String>(),
    focusMetric: j['focus_metric'] as String? ?? '',
    createdAt: DateTime.now(),
  );
}

class InsightHighlight {
  const InsightHighlight({required this.metric, required this.text, required this.trend});
  final String metric;
  final String text;
  final String trend;
}

class AiCoachService {
  AiCoachService(this._client);
  final ClaudeClient _client;

  List<Map<String, Object?>> _system(String healthContext) => [
    {
      'type': 'text',
      'text': _coachPrompt,
      'cache_control': {'type': 'ephemeral'},
    },
    {
      'type': 'text',
      'text':
          '# ข้อมูลสุขภาพปัจจุบันของผู้ใช้ (วันนี้ ${DateTime.now().toIso8601String().substring(0, 10)})\n\n'
          '$healthContext',
    },
  ];

  Future<DailyInsight> dailyInsight(String healthContext) async {
    final json = await _client.json(
      system: _system(healthContext),
      messages: const [
        ChatTurn('user', 'วิเคราะห์ข้อมูลสุขภาพของฉัน โดยเน้นวันนี้เทียบกับวันก่อน ๆ แล้วสรุปเป็น daily insight'),
      ],
      schema: insightSchema,
      effort: 'medium',
    );
    return DailyInsight.fromJson(json);
  }

  Stream<ClaudeEvent> chat(String healthContext, List<ChatTurn> history) =>
      _client.stream(system: _system(healthContext), messages: history, effort: 'low');
}

// ------------------------------------------------------------------ AI โค้ชการนอน

const sleepSchema = <String, Object?>{
  'type': 'object',
  'additionalProperties': false,
  'required': ['headline', 'summary', 'deep_sleep', 'tonight_plan', 'habits', 'warnings'],
  'properties': {
    'headline': {'type': 'string', 'description': 'สรุปการนอนสั้น ๆ ไม่เกิน 10 คำ'},
    'summary': {'type': 'string', 'description': '2–3 ประโยค อ้างอิงตัวเลขจริง เทียบกับคืนก่อน ๆ'},
    'deep_sleep': {
      'type': 'string',
      'description': 'วิเคราะห์การหลับลึกโดยเฉพาะ: ปริมาณ สัดส่วน ช่วงเวลาที่หลับลึก ปัจจัยในวันนั้นที่อาจเกี่ยวข้อง',
    },
    'tonight_plan': {
      'type': 'array',
      'description': 'แผนคืนนี้เพื่อหลับลึกขึ้น 3–5 ขั้น เรียงตามเวลา',
      'items': {
        'type': 'object',
        'additionalProperties': false,
        'required': ['time', 'action'],
        'properties': {
          'time': {'type': 'string', 'description': 'เวลา เช่น 19:00 หรือ "ก่อนนอน 1 ชม."'},
          'action': {'type': 'string'},
        },
      },
    },
    'habits': {
      'type': 'array',
      'description': 'นิสัยระยะยาวที่ช่วยการหลับลึก 2–3 ข้อ เฉพาะเจาะจงกับข้อมูลของผู้ใช้',
      'items': {'type': 'string'},
    },
    'warnings': {
      'type': 'array',
      'description': 'สัญญาณที่ควรปรึกษาแพทย์ (เช่น ตื่นบ่อยมากต่อเนื่อง SpO2 ต่ำตอนนอน) ถ้าไม่มีให้เป็น array ว่าง',
      'items': {'type': 'string'},
    },
  },
};

class SleepReport {
  const SleepReport({
    required this.headline,
    required this.summary,
    required this.deepSleep,
    required this.tonightPlan,
    required this.habits,
    required this.warnings,
  });

  final String headline;
  final String summary;
  final String deepSleep;
  final List<(String time, String action)> tonightPlan;
  final List<String> habits;
  final List<String> warnings;

  factory SleepReport.fromJson(Map<String, Object?> j) => SleepReport(
    headline: j['headline'] as String? ?? '',
    summary: j['summary'] as String? ?? '',
    deepSleep: j['deep_sleep'] as String? ?? '',
    tonightPlan: [
      for (final p in (j['tonight_plan'] as List? ?? const []).cast<Map<String, Object?>>())
        (p['time'] as String? ?? '', p['action'] as String? ?? ''),
    ],
    habits: (j['habits'] as List? ?? const []).cast<String>(),
    warnings: (j['warnings'] as List? ?? const []).cast<String>(),
  );
}

extension SleepCoach on AiCoachService {
  Future<SleepReport> sleepReport(String healthContext, String sleepContext) async {
    final json = await _client.json(
      system: _system(healthContext),
      messages: [
        ChatTurn(
          'user',
          'ช่วยวิเคราะห์การนอนของฉัน โดยเน้นการหลับลึกและคุณภาพการนอน แล้ววางแผนให้คืนนี้หลับลึกขึ้น\n\n$sleepContext',
        ),
      ],
      schema: sleepSchema,
      effort: 'medium',
    );
    return SleepReport.fromJson(json);
  }
}

// ------------------------------------------------------------------ ผู้ช่วยนอน-ตื่น (ข้อความสำหรับอ่านออกเสียง)

const voiceMessagesSchema = <String, Object?>{
  'type': 'object',
  'additionalProperties': false,
  'required': ['wind', 'bed', 'wake'],
  'properties': {
    'wind': {'type': 'string', 'description': 'ข้อความเตือนเตรียมตัวนอน'},
    'bed': {'type': 'string', 'description': 'ข้อความเตือนได้เวลานอน'},
    'wake': {'type': 'string', 'description': 'ข้อความปลุกตอนเช้า'},
  },
};

extension VoiceAssistant on AiCoachService {
  /// ให้ Claude เขียนข้อความเตือนนอน/ตื่น สำหรับให้เสียงผู้หญิงไทยอ่านออกเสียง
  Future<Map<String, String>> voiceMessages(
    String healthContext, {
    required String name,
    required String bedtime,
    required String wakeTime,
    required int windDownMinutes,
  }) async {
    final json = await _client.json(
      system: _system(healthContext),
      messages: [
        ChatTurn('user', '''
เขียนข้อความ 3 ข้อความ ให้ระบบอ่านออกเสียงภาษาไทย (เสียงผู้หญิง) พูดกับผู้ใช้${name.isEmpty ? '' : 'ชื่อ "$name"'}
- wind: พูดตอนก่อนเวลานอน $windDownMinutes นาที ชวนผ่อนคลาย/เตรียมตัว
- bed: พูดตอนเวลานอน $bedtime ชวนปิดไฟเข้านอน
- wake: พูดตอนปลุก $wakeTime ทักทายตอนเช้าอย่างสดใส ชวนลุกขึ้น
กติกาสำคัญ (เพื่อให้อ่านออกเสียงชัด):
- ภาษาพูดสุภาพแบบผู้หญิง ลงท้าย "ค่ะ" หรือ "นะคะ" อบอุ่นเป็นกันเอง
- ข้อความละ 2–3 ประโยคสั้น ไม่เกิน 220 ตัวอักษร
- เขียนตัวเลขเป็นคำอ่าน เช่น "แปดพันก้าว" "สี่ทุ่มครึ่ง" ห้ามใช้ตัวย่อ (ชม. น. %) ห้ามอีโมจิ ห้ามสัญลักษณ์ ห้าม markdown
- อ้างอิงข้อมูลจริงของวันนี้หรือเมื่อคืนอย่างน้อย 1 อย่าง (ก้าว ความเครียด การนอน หลับลึก) และให้เคล็ดลับเรื่องหลับลึก 1 ข้อใน wind หรือ bed
- ห้ามวินิจฉัยโรค'''),
      ],
      schema: voiceMessagesSchema,
      effort: 'low',
      maxTokens: 4000,
    );
    return {
      for (final k in const ['wind', 'bed', 'wake']) k: (json[k] as String? ?? '').trim(),
    };
  }
}
