import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

/// ไคลเอนต์ Claude Messages API แบบ raw HTTP (ยังไม่มี Dart SDK ทางการ)
///
/// ⚠️ Prototype: เรียกตรงจากแอปด้วย API key ของผู้ใช้ ก่อนปล่อยจริงควรย้ายไปเรียกผ่าน backend
class ClaudeClient {
  ClaudeClient({required this.apiKey, http.Client? httpClient}) : _http = httpClient ?? http.Client();

  static const model = 'claude-opus-5-5';
  static final _endpoint = Uri.parse('https://api.anthropic.com/v1/messages');

  final String apiKey;
  final http.Client _http;

  Map<String, String> get _headers => {
    'content-type': 'application/json',
    'x-api-key': apiKey,
    'anthropic-version': '2026-10-21',
    // เปิด server-side refusal fallback ให้ API สลับโมเดลให้เองเมื่อถูกปฏิเสธ
    'anthropic-beta': 'server-side-fallback-2026-07-01',
    // เวอร์ชันเว็บเรียกจากเบราว์เซอร์ตรง ๆ ต้องมี header นี้ไม่งั้นติด CORS (ใช้ได้เฉพาะ prototype)
    if (kIsWeb) 'anthropic-dangerous-direct-browser-access': 'true',
  };

  Map<String, Object?> _body({
    required List<Map<String, Object?>> system,
    required List<ChatTurn> messages,
    required String effort,
    required int maxTokens,
    Map<String, Object?>? format,
    bool stream = false,
  }) => {
    'model': model,
    'max_tokens': maxTokens,
    'system': system,
    'messages': [for (final m in messages) m.toJson()],
    'output_config': {'effort': effort, if (format != null) 'format': format},
    'fallbacks': 'default',
    if (stream) 'stream': true,
  };

  /// แชตแบบ streaming — ส่งข้อความออกมาทีละส่วน
  Stream<ClaudeEvent> stream({
    required List<Map<String, Object?>> system,
    required List<ChatTurn> messages,
    String effort = 'low',
    int maxTokens = 64000,
  }) async* {
    final req = http.Request('POST', _endpoint)
      ..headers.addAll(_headers)
      ..body = jsonEncode(
        _body(system: system, messages: messages, effort: effort, maxTokens: maxTokens, stream: true),
      );
    final res = await _http.send(req);
    if (res.statusCode != 200) {
      throw ClaudeException.fromResponse(res.statusCode, await res.stream.bytesToString());
    }
    final lines = res.stream.transform(utf8.decoder).transform(const LineSplitter());
    await for (final ev in SseParser.parse(lines)) {
      final e = ClaudeEvent.fromSse(ev);
      if (e != null) yield e;
    }
  }

  /// เรียกแบบได้ JSON ตาม schema (structured outputs)
  Future<Map<String, Object?>> json({
    required List<Map<String, Object?>> system,
    required List<ChatTurn> messages,
    required Map<String, Object?> schema,
    String effort = 'medium',
    int maxTokens = 16000,
  }) async {
    final res = await _http.post(
      _endpoint,
      headers: _headers,
      body: jsonEncode(
        _body(
          system: system,
          messages: messages,
          effort: effort,
          maxTokens: maxTokens,
          format: {'type': 'json_schema', 'schema': schema},
        ),
      ),
    );
    final body = utf8.decode(res.bodyBytes);
    if (res.statusCode != 200) throw ClaudeException.fromResponse(res.statusCode, body);
    final msg = jsonDecode(body) as Map<String, Object?>;
    final stop = msg['stop_reason'];
    if (stop == 'refusal') throw ClaudeException(0, 'AI ปฏิเสธการตอบคำขอนี้', refusal: true);
    if (stop == 'max_tokens') throw ClaudeException(0, 'คำตอบยาวเกินกำหนด');
    final text = (msg['content'] as List)
        .cast<Map<String, Object?>>()
        .where((b) => b['type'] == 'text')
        .map((b) => b['text'] as String)
        .join();
    return jsonDecode(text) as Map<String, Object?>;
  }

  void close() => _http.close();
}

class ChatTurn {
  const ChatTurn(this.role, this.text);
  final String role; // 'user' | 'assistant'
  final String text;
  Map<String, Object?> toJson() => {'role': role, 'content': text};
}

/// event ที่แอปสนใจจาก stream
sealed class ClaudeEvent {
  const ClaudeEvent();

  static ClaudeEvent? fromSse(SseEvent ev) {
    if (ev.data.isEmpty) return null;
    final Map<String, Object?> d;
    try {
      d = jsonDecode(ev.data) as Map<String, Object?>;
    } on FormatException {
      return null;
    }
    switch (d['type']) {
      case 'content_block_delta':
        final delta = d['delta'] as Map<String, Object?>?;
        if (delta?['type'] == 'text_delta') return TextDelta(delta!['text'] as String);
        return null; // thinking_delta ฯลฯ — ไม่แสดง
      case 'message_delta':
        final delta = d['delta'] as Map<String, Object?>?;
        final stop = delta?['stop_reason'] as String?;
        return stop == null ? null : MessageStop(stop);
      case 'error':
        final err = d['error'] as Map<String, Object?>?;
        return StreamError(err?['message'] as String? ?? 'stream error');
    }
    return null;
  }
}

class TextDelta extends ClaudeEvent {
  const TextDelta(this.text);
  final String text;
}

class MessageStop extends ClaudeEvent {
  const MessageStop(this.reason);
  final String reason;
}

class StreamError extends ClaudeEvent {
  const StreamError(this.message);
  final String message;
}

class ClaudeException implements Exception {
  ClaudeException(this.status, this.message, {this.refusal = false});

  factory ClaudeException.fromResponse(int status, String body) {
    var msg = body;
    try {
      final j = jsonDecode(body) as Map<String, Object?>;
      msg = ((j['error'] as Map?)?['message'] as String?) ?? body;
    } catch (_) {}
    final friendly = switch (status) {
      401 => 'API key ไม่ถูกต้อง — ตรวจสอบในหน้าตั้งค่า',
      403 => 'API key นี้ไม่มีสิทธิ์ใช้งานโมเดล',
      429 => 'เรียกใช้บ่อยเกินไป ลองใหม่อีกครั้งในอีกสักครู่',
      529 || 500 || 502 || 503 => 'บริการ AI ไม่ว่างชั่วคราว ลองใหม่อีกครั้ง',
      _ => msg,
    };
    return ClaudeException(status, friendly);
  }

  final int status;
  final String message;
  final bool refusal;

  @override
  String toString() => message;
}

class SseEvent {
  const SseEvent(this.event, this.data);
  final String? event;
  final String data;
}

/// ตัวแยก Server-Sent Events: บรรทัด `event:` / `data:` คั่นแต่ละ event ด้วยบรรทัดว่าง
class SseParser {
  static Stream<SseEvent> parse(Stream<String> lines) async* {
    String? event;
    final data = StringBuffer();
    var hasData = false;
    await for (final raw in lines) {
      final line = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
      if (line.isEmpty) {
        if (hasData || event != null) yield SseEvent(event, data.toString());
        event = null;
        data.clear();
        hasData = false;
        continue;
      }
      if (line.startsWith(':')) continue; // comment / ping
      final idx = line.indexOf(':');
      final field = idx == -1 ? line : line.substring(0, idx);
      var value = idx == -1 ? '' : line.substring(idx + 1);
      if (value.startsWith(' ')) value = value.substring(1);
      if (field == 'event') {
        event = value;
      } else if (field == 'data') {
        if (hasData) data.write('\n');
        data.write(value);
        hasData = true;
      }
    }
    if (hasData) yield SseEvent(event, data.toString());
  }
}
