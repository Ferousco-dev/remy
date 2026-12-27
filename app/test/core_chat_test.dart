import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:remy/core/core_replies.dart';
import 'package:remy/core/replies.dart';

const _key = 'sk-test-do-not-leak';

const _events = [
  '{"type":"message_start","message":{"usage":{"input_tokens":3}}}',
  '{"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}',
  '{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hello from the core."}}',
  '{"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":4}}',
  '{"type":"message_stop"}',
];

// The whole path for real: Dart, a background isolate, FFI, the Go core and
// an HTTP request, with a stand-in for Claude on this machine.
// Needs the core built first: scripts/build-core.sh host
void main() {
  final path = '${Directory.current.parent.path}/build/host/libremy.dylib';
  late HttpServer server;
  var status = 200;
  final seen = <({String? key, Map<String, Object?> body})>[];

  setUpAll(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = await utf8.decodeStream(request);
      seen.add((
        key: request.headers.value('x-api-key'),
        body: jsonDecode(body) as Map<String, Object?>,
      ));
      request.response.statusCode = status;
      request.response.write(
        status == 200 ? _events.map((e) => 'data: $e\n\n').join() : 'no: $_key',
      );
      await request.response.close();
    });
  });

  tearDownAll(() => server.close(force: true));

  Future<String> ask() =>
      CoreReplies(
        libraryPath: path,
        address: 'http://127.0.0.1:${server.port}',
      ).reply(
        provider: 'claude',
        key: _key,
        system: 'Be brief.',
        turns: const [Turn(fromUser: true, text: 'hi')],
      );

  test('a chat reaches the model through the core and comes back', () async {
    expect(await ask(), 'Hello from the core.');
    expect(seen.single.key, _key);
    expect(seen.single.body['system'], 'Be brief.');
    expect(seen.single.body['model'], 'claude-opus-5-6');
    expect(jsonEncode(seen.single.body), isNot(contains(_key)));
  });

  test('a refused key comes back as a plain line without the key', () async {
    status = 401;
    await expectLater(
      ask(),
      throwsA(
        isA<ReplyFailure>()
            .having((e) => e.message, 'message', contains('did not accept'))
            .having((e) => e.message, 'message', isNot(contains(_key))),
      ),
    );
  });

  test('the core will not send a key to an address off this device', () async {
    final before = seen.length;
    await expectLater(
      CoreReplies(libraryPath: path, address: 'https://example.com').reply(
        provider: 'claude',
        key: _key,
        system: '',
        turns: const [Turn(fromUser: true, text: 'hi')],
      ),
      throwsA(isA<ReplyFailure>()),
    );
    expect(seen.length, before);
  });
}
