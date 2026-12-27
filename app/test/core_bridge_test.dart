import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:remy/core/remy_core.dart';

// Needs the core built for this machine first: scripts/build-core.sh host
void main() {
  final path = '${Directory.current.parent.path}/build/host/libremy.dylib';
  late RemyCore core;

  setUpAll(() {
    expect(
      File(path).existsSync(),
      isTrue,
      reason: 'Run scripts/build-core.sh host before the app tests.',
    );
    core = RemyCore(DynamicLibrary.open(path));
  });

  test('Flutter reaches the Go core and gets its version back', () {
    final info = core.call('core.info') as Map<String, Object?>;
    expect(info['version'], '0.1.0');
    expect(info['platform'], contains('/'));
  });

  test('an unknown request comes back as a plain error, not a crash', () {
    expect(
      () => core.call('shell.exec', {'cmd': 'rm -rf /'}),
      throwsA(
        isA<RemyCoreException>()
            .having((e) => e.code, 'code', 'unknown_method')
            .having((e) => e.message, 'message', isNot(contains('{')))
            .having(
              (e) => e.toString(),
              'printed',
              isNot(contains('This version')),
            ),
      ),
    );
  });

  test('text outside plain English survives the trip both ways', () {
    expect(
      () => core.call('Ẹ kú àárọ̀ 🐭'),
      throwsA(
        isA<RemyCoreException>().having(
          (e) => e.code,
          'code',
          'unknown_method',
        ),
      ),
    );
  });

  test('many calls in a row do not break memory handling', () {
    for (var i = 0; i < 2000; i++) {
      expect((core.call('core.info') as Map)['version'], '0.1.0');
    }
  });

  test('a request over the size limit is refused by the core', () {
    expect(
      () => core.call('x' * (1 << 20)),
      throwsA(
        isA<RemyCoreException>().having((e) => e.code, 'code', 'too_large'),
      ),
    );
  });
}
