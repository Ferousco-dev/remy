import 'dart:ffi';
import 'dart:isolate';

import 'remy_core.dart';
import 'replies.dart';

/// Answers through the Go core. Each call runs on its own isolate, because a
/// call into the core blocks until the whole reply is back.
class CoreReplies implements ReplySource {
  const CoreReplies({this.libraryPath, this.address});

  /// Where the core library is. Null means the usual place for this device.
  final String? libraryPath;

  /// For tests: a stand-in model server on this device. The core refuses any
  /// address that is not on this device.
  final String? address;

  @override
  Future<String> reply({
    required String provider,
    required String key,
    required String system,
    required List<Turn> turns,
  }) async {
    final path = libraryPath;
    final params = {
      'provider': provider,
      'key': key,
      'system': system,
      'address': ?address,
      'messages': [
        for (final turn in turns)
          {'from': turn.fromUser ? 'user' : 'remy', 'text': turn.text},
      ],
    };
    try {
      final result = await Isolate.run(() {
        final core = path == null
            ? RemyCore.open()
            : RemyCore(DynamicLibrary.open(path));
        return core.call('chat.send', params);
      });
      final text = result is Map ? result['text'] : null;
      if (text is String && text.isNotEmpty) return text;
      throw const ReplyFailure(_fallback);
    } on RemyCoreException catch (e) {
      throw ReplyFailure(e.message);
    } on ArgumentError {
      // The core library could not be loaded.
      throw const ReplyFailure(_fallback);
    }
  }

  static const _fallback =
      'Something went wrong inside Remy. Please try again.';
}

ReplySource? platformReplies() => const CoreReplies();
