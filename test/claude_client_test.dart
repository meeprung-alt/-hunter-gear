import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hunter_gear/ai/ai_coach_service.dart';
import 'package:hunter_gear/ai/claude_client.dart';

void main() {
  group('SseParser', () {
    test('parses events separated by blank lines, ignores comments', () async {
      final lines = Stream.fromIterable([
        ': ping',
        'event: message_start',
        'data: {"type":"message_start"}',
        '',
        'event: content_block_delta',
        'data: {"type":"content_block_delta","index":0,',
        'data: "delta":{"type":"text_delta","text":"สวัสดี"}}',
        '',
      ]);
      final events = await SseParser.parse(lines).toList();
      expect(events, hasLength(2));
      expect(events[0].event, 'message_start');
      expect(events[1].event, 'content_block_delta');
      // หลายบรรทัด data ต่อกันด้วย \n แล้วยังเป็น JSON ที่ถูกต้อง
      final e = ClaudeEvent.fromSse(events[1]);
      expect(e, isA<TextDelta>());
      expect((e as TextDelta).text, 'สวัสดี');
    });

    test('handles CRLF line endings and trailing event without blank line', () async {
      final events = await SseParser.parse(
        Stream.fromIterable([
          'event: message_delta\r',
          'data: {"type":"message_delta","delta":{"stop_reason":"refusal"}}\r',
        ]),
      ).toList();
      expect(events.single.event, 'message_delta');
      final e = ClaudeEvent.fromSse(events.single);
      expect((e as MessageStop).reason, 'refusal');
    });
  });

  group('ClaudeEvent.fromSse', () {
    test('ignores thinking deltas and maps error events', () {
      expect(
        ClaudeEvent.fromSse(
          const SseEvent(
            'content_block_delta',
            '{"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":""}}',
          ),
        ),
        isNull,
      );
      final err = ClaudeEvent.fromSse(
        const SseEvent('error', '{"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}'),
      );
      expect((err as StreamError).message, 'Overloaded');
    });
  });

  group('ClaudeClient', () {
    test('stream() sends correct headers/body and yields text', () async {
      late http.BaseRequest captured;
      late Map<String, dynamic> body;
      final mock = MockClient.streaming((req, bodyStream) async {
        captured = req;
        body = jsonDecode(await bodyStream.bytesToString()) as Map<String, dynamic>;
        const sse =
            'event: content_block_delta\n'
            'data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hello "}}\n\n'
            'event: content_block_delta\n'
            'data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"world"}}\n\n'
            'event: message_delta\n'
            'data: {"type":"message_delta","delta":{"stop_reason":"end_turn"}}\n\n';
        return http.StreamedResponse(Stream.value(utf8.encode(sse)), 200);
      });
      final client = ClaudeClient(apiKey: 'test-key', httpClient: mock);
      final events = await client
          .stream(
            system: const [
              {'type': 'text', 'text': 'sys'},
            ],
            messages: const [ChatTurn('user', 'hi')],
          )
          .toList();

      expect(captured.url.toString(), 'https://api.anthropic.com/v1/messages');
      expect(captured.headers['x-api-key'], 'test-key');
      expect(captured.headers['anthropic-version'], '2026-10-21');
      expect(body['model'], 'claude-opus-5-5');
      expect(body['stream'], true);
      expect(body['fallbacks'], 'default');
      expect(body['output_config'], {'effort': 'low'});
      expect(body.containsKey('thinking'), isFalse);
      expect(events.whereType<TextDelta>().map((e) => e.text).join(), 'Hello world');
      expect((events.last as MessageStop).reason, 'end_turn');
    });

    test('json() sends schema and parses text block, skipping thinking', () async {
      late Map<String, dynamic> body;
      final mock = MockClient((req) async {
        body = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'stop_reason': 'end_turn',
              'content': [
                {'type': 'thinking', 'thinking': '', 'signature': 'x'},
                {'type': 'text', 'text': '{"headline":"ดีมาก"}'},
              ],
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final client = ClaudeClient(apiKey: 'k', httpClient: mock);
      final out = await client.json(system: const [], messages: const [ChatTurn('user', 'x')], schema: insightSchema);
      expect(out['headline'], 'ดีมาก');
      final fmt = (body['output_config'] as Map)['format'] as Map;
      expect(fmt['type'], 'json_schema');
      expect((fmt['schema'] as Map)['additionalProperties'], false);
    });

    test('maps HTTP errors and refusals to ClaudeException', () async {
      final unauthorized = ClaudeClient(
        apiKey: 'bad',
        httpClient: MockClient(
          (_) async => http.Response(
            '{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}',
            401,
          ),
        ),
      );
      expect(
        () => unauthorized.json(system: const [], messages: const [], schema: const {}),
        throwsA(isA<ClaudeException>().having((e) => e.status, 'status', 401)),
      );

      final refusal = ClaudeClient(
        apiKey: 'k',
        httpClient: MockClient((_) async => http.Response('{"stop_reason":"refusal","content":[]}', 200)),
      );
      expect(
        () => refusal.json(system: const [], messages: const [], schema: const {}),
        throwsA(isA<ClaudeException>().having((e) => e.refusal, 'refusal', true)),
      );
    });
  });

  test('DailyInsight.fromJson tolerates missing fields', () {
    final i = DailyInsight.fromJson({
      'headline': 'h',
      'summary': 's',
      'highlights': [
        {'metric': 'hr', 'text': 't', 'trend': 'up'},
      ],
      'recommendations': [
        {'title': 'a', 'detail': 'b'},
      ],
    });
    expect(i.highlights.single.metric, 'hr');
    expect(i.recommendations.single.$1, 'a');
    expect(i.warnings, isEmpty);
  });
}
