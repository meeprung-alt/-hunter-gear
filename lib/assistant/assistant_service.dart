import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// เสียงภาษาไทยที่มีในเครื่อง
class ThaiVoice {
  const ThaiVoice({required this.name, required this.quality, required this.network, required this.installed});
  final String name;
  final int quality;
  final bool network;
  final bool installed;

  /// ชื่ออ่านง่าย เช่น "เสียง 1 (คุณภาพสูง)"
  String label(int index) =>
      'เสียง ${index + 1}${quality >= 400 ? ' · คุณภาพสูง' : ''}${network ? ' · ใช้อินเทอร์เน็ต' : ''}${installed ? '' : ' · ยังไม่ดาวน์โหลด'}';
}

/// ช่วงเวลาที่ผู้ช่วยพูดเตือน
enum AssistantSlot {
  wind('wind', 'เตรียมตัวนอน'),
  bed('bed', 'ได้เวลานอน'),
  wake('wake', 'ตื่นนอน');

  const AssistantSlot(this.id, this.label);
  final String id;
  final String label;
}

class AssistantConfig {
  const AssistantConfig({
    this.enabled = false,
    this.bedHour = 22,
    this.bedMinute = 30,
    this.wakeHour = 6,
    this.wakeMinute = 30,
    this.windDownMinutes = 30,
    this.voice = '',
    this.rate = 0.9,
    this.pitch = 1.05,
    this.messages = const {},
    this.messagesAt,
  });

  final bool enabled;
  final int bedHour, bedMinute, wakeHour, wakeMinute;

  /// เตือนเตรียมตัวนอนก่อนเวลานอนกี่นาที (0 = ไม่เตือน)
  final int windDownMinutes;

  /// ชื่อเสียงของ Android TTS ('' = เลือกเสียงไทยที่ดีที่สุดอัตโนมัติ)
  final String voice;

  /// ความเร็วพูด (1.0 = ปกติ) — ค่าเริ่มต้นช้าลงเล็กน้อยให้ฟังชัด
  final double rate;
  final double pitch;

  /// ข้อความที่จะพูด แยกตามช่วง (id → ข้อความ)
  final Map<String, String> messages;
  final DateTime? messagesAt;

  (int, int) timeOf(AssistantSlot s) => switch (s) {
    AssistantSlot.bed => (bedHour, bedMinute),
    AssistantSlot.wake => (wakeHour, wakeMinute),
    AssistantSlot.wind => _minus(bedHour, bedMinute, windDownMinutes),
  };

  static (int, int) _minus(int h, int m, int minutes) {
    var t = h * 60 + m - minutes;
    while (t < 0) {
      t += 24 * 60;
    }
    return (t ~/ 60, t % 60);
  }

  /// ระยะเวลานอนตามที่ตั้ง (ชั่วโมง)
  double get plannedHours {
    var d = (wakeHour * 60 + wakeMinute) - (bedHour * 60 + bedMinute);
    if (d <= 0) d += 24 * 60;
    return d / 60;
  }

  AssistantConfig copyWith({
    bool? enabled,
    int? bedHour,
    int? bedMinute,
    int? wakeHour,
    int? wakeMinute,
    int? windDownMinutes,
    String? voice,
    double? rate,
    double? pitch,
    Map<String, String>? messages,
    DateTime? messagesAt,
  }) => AssistantConfig(
    enabled: enabled ?? this.enabled,
    bedHour: bedHour ?? this.bedHour,
    bedMinute: bedMinute ?? this.bedMinute,
    wakeHour: wakeHour ?? this.wakeHour,
    wakeMinute: wakeMinute ?? this.wakeMinute,
    windDownMinutes: windDownMinutes ?? this.windDownMinutes,
    voice: voice ?? this.voice,
    rate: rate ?? this.rate,
    pitch: pitch ?? this.pitch,
    messages: messages ?? this.messages,
    messagesAt: messagesAt ?? this.messagesAt,
  );

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'bedHour': bedHour,
    'bedMinute': bedMinute,
    'wakeHour': wakeHour,
    'wakeMinute': wakeMinute,
    'windDown': windDownMinutes,
    'voice': voice,
    'rate': rate,
    'pitch': pitch,
    'messages': messages,
    'messagesAt': messagesAt?.millisecondsSinceEpoch,
  };

  factory AssistantConfig.fromJson(Map<String, Object?> j) => AssistantConfig(
    enabled: j['enabled'] as bool? ?? false,
    bedHour: j['bedHour'] as int? ?? 22,
    bedMinute: j['bedMinute'] as int? ?? 30,
    wakeHour: j['wakeHour'] as int? ?? 6,
    wakeMinute: j['wakeMinute'] as int? ?? 30,
    windDownMinutes: j['windDown'] as int? ?? 30,
    voice: j['voice'] as String? ?? '',
    rate: (j['rate'] as num?)?.toDouble() ?? 0.9,
    pitch: (j['pitch'] as num?)?.toDouble() ?? 1.05,
    messages: {for (final e in ((j['messages'] as Map?) ?? const {}).entries) e.key as String: e.value as String},
    messagesAt: j['messagesAt'] == null ? null : DateTime.fromMillisecondsSinceEpoch(j['messagesAt'] as int),
  );
}

/// ข้อความสำเร็จรูป (ใช้เมื่อยังไม่มี AI) — เขียนเป็นภาษาพูด ไม่มีตัวย่อ อ่านออกเสียงได้ชัด
Map<String, String> fallbackMessages({String name = '', double sleepHours = 8, int windDown = 30}) {
  final you = name.trim().isEmpty ? 'คุณ' : 'คุณ$name';
  final hours = sleepHours.round();
  return {
    'wind':
        'สวัสดีค่ะ$you อีก${_thaiNumber(windDown)}นาทีจะถึงเวลานอนแล้วนะคะ ลองหรี่ไฟ วางโทรศัพท์ และผ่อนคลายร่างกายช้า ๆ เพื่อเตรียมหลับลึกค่ะ',
    'bed':
        'ได้เวลานอนแล้วค่ะ$you ปิดไฟ หายใจเข้าลึก ๆ แล้วพักผ่อนให้เต็มที่นะคะ คืนนี้ตั้งใจนอนให้ได้${_thaiNumber(hours)}ชั่วโมงค่ะ ฝันดีนะคะ',
    'wake':
        'อรุณสวัสดิ์ค่ะ$you ได้เวลาตื่นนอนแล้วนะคะ ลุกขึ้นยืดเส้นยืดสาย ดื่มน้ำสักแก้ว แล้วเปิดแอปดูผลการนอนเมื่อคืนได้เลยค่ะ',
  };
}

String _thaiNumber(int n) {
  const words = ['ศูนย์', 'หนึ่ง', 'สอง', 'สาม', 'สี่', 'ห้า', 'หก', 'เจ็ด', 'แปด', 'เก้า'];
  if (n < 10) return words[n];
  if (n < 100) {
    final t = n ~/ 10, u = n % 10;
    final tens = t == 1
        ? 'สิบ'
        : t == 2
        ? 'ยี่สิบ'
        : '${words[t]}สิบ';
    return u == 0 ? tens : '$tens${u == 1 ? 'เอ็ด' : words[u]}';
  }
  return '$n';
}

class AssistantStore {
  static const _key = 'assistant_config';

  Future<AssistantConfig> load() async {
    final s = (await SharedPreferences.getInstance()).getString(_key);
    return s == null ? const AssistantConfig() : AssistantConfig.fromJson(jsonDecode(s) as Map<String, Object?>);
  }

  Future<void> save(AssistantConfig c) async =>
      (await SharedPreferences.getInstance()).setString(_key, jsonEncode(c.toJson()));
}

class AlarmStatus {
  const AlarmStatus({this.systemNext, this.systemNextIsOurs = false, this.stamps = const {}});

  /// ปลุกถัดไปของทั้งเครื่อง (ถ้าเป็นของแอปนี้ systemNextIsOurs = true)
  final DateTime? systemNext;
  final bool systemNextIsOurs;

  /// `armed_<id>` = เวลาที่ตั้งไว้, `fired_<id>` = เวลาที่ปลุกทำงานจริงล่าสุด
  final Map<String, DateTime?> stamps;

  DateTime? firedAt(AssistantSlot s) => stamps['fired_${s.id}'];
  DateTime? armedFor(AssistantSlot s) => stamps['armed_${s.id}'];
}

/// ช่องทางไปฝั่ง Android (AssistantBridge.kt) — บนเว็บไม่มีผล
class AssistantPlatform {
  static const _ch = MethodChannel('hunter/assistant');

  static bool get supported => !kIsWeb;

  static Future<({List<ThaiVoice> voices, bool thaiAvailable})> voices() async {
    if (!supported) return (voices: const <ThaiVoice>[], thaiAvailable: false);
    final m = await _ch.invokeMapMethod<String, Object?>('voices') ?? const {};
    final list = (m['voices'] as List? ?? const []).cast<Map<Object?, Object?>>();
    return (
      voices: [
        for (final v in list)
          ThaiVoice(
            name: v['name'] as String,
            quality: (v['quality'] as num?)?.toInt() ?? 0,
            network: v['network'] as bool? ?? false,
            installed: v['installed'] as bool? ?? true,
          ),
      ],
      thaiAvailable: m['thaiAvailable'] as bool? ?? false,
    );
  }

  static Future<void> speak(String text, AssistantConfig c) async {
    if (!supported) return;
    await _ch.invokeMethod('speak', {'text': text, 'voice': c.voice, 'rate': c.rate, 'pitch': c.pitch});
  }

  static Future<void> stop() async => supported ? _ch.invokeMethod('stop') : null;

  static Future<void> installVoiceData() async => supported ? _ch.invokeMethod('installVoiceData') : null;

  static Future<bool> exactAlarmAllowed() async =>
      supported ? (await _ch.invokeMethod<bool>('exactAlarmAllowed') ?? true) : true;

  static Future<void> openExactAlarmSettings() async => supported ? _ch.invokeMethod('openExactAlarmSettings') : null;

  /// ตั้ง/ยกเลิกการเตือนทั้ง 3 ช่วงตามค่าปัจจุบัน
  static Future<void> apply(AssistantConfig c) async {
    if (!supported) return;
    final fallback = fallbackMessages(sleepHours: c.plannedHours, windDown: c.windDownMinutes);
    for (final slot in AssistantSlot.values) {
      final on = c.enabled && (slot != AssistantSlot.wind || c.windDownMinutes > 0);
      if (!on) {
        await _ch.invokeMethod('cancel', {'id': slot.id});
        continue;
      }
      final (h, m) = c.timeOf(slot);
      await _ch.invokeMethod('schedule', {
        'id': slot.id,
        'hour': h,
        'minute': m,
        'title': 'Hunter Coach · ${slot.label}',
        'text': c.messages[slot.id] ?? fallback[slot.id]!,
        'voice': c.voice,
        'rate': c.rate,
        'pitch': c.pitch,
        // ปลุกตื่นพูดซ้ำ 2 รอบ ให้แน่ใจว่าได้ยิน
        'repeat': slot == AssistantSlot.wake ? 2 : 1,
        'enabled': true,
      });
    }
  }

  /// สถานะปลุก: เวลาตั้ง/ทำงานล่าสุด (stamps) + ปลุกถัดไปที่ระบบเครื่องถืออยู่จริง
  static Future<AlarmStatus?> status() async {
    if (!supported) return null;
    final m = await _ch.invokeMapMethod<String, Object?>('status') ?? const {};
    DateTime? t(Object? v) => v is int && v > 0 ? DateTime.fromMillisecondsSinceEpoch(v) : null;
    final stamps = (m['stamps'] as Map?) ?? const {};
    return AlarmStatus(
      systemNext: t(m['systemNextAt']),
      systemNextIsOurs: m['systemNextIsOurs'] as bool? ?? false,
      stamps: {for (final e in stamps.entries) e.key as String: t(e.value)},
    );
  }

  /// ทดสอบปลุกจริงผ่านระบบนาฬิกาปลุกของเครื่องในอีก [seconds] วินาที (ปิดจอทิ้งไว้ได้)
  static Future<void> testAlarm({int seconds = 60}) async =>
      supported ? _ch.invokeMethod('testAlarm', {'id': 'wake', 'seconds': seconds}) : null;

  /// ทดสอบเสียงเตือนจริง (ผ่าน service เดียวกับตอนถึงเวลา)
  static Future<void> test(AssistantSlot slot, String text) async =>
      supported ? _ch.invokeMethod('test', {'id': slot.id, 'text': text}) : null;
}
