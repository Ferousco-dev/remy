import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

typedef _AllocNative = Pointer<Uint8> Function(Size);
typedef _Alloc = Pointer<Uint8> Function(int);
typedef _CallNative = Pointer<Uint8> Function(Pointer<Uint8>);
typedef _Call = Pointer<Uint8> Function(Pointer<Uint8>);
typedef _FreeNative = Void Function(Pointer<Uint8>);
typedef _Free = void Function(Pointer<Uint8>);

/// An error the core reported. [message] is plain enough to show a person.
class RemyCoreException implements Exception {
  const RemyCoreException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'RemyCoreException($code)';
}

/// The app's only way into the Go core: JSON in, JSON out.
class RemyCore {
  RemyCore(DynamicLibrary library)
    : _alloc = library.lookupFunction<_AllocNative, _Alloc>('remy_alloc'),
      _call = library.lookupFunction<_CallNative, _Call>('remy_call'),
      _free = library.lookupFunction<_FreeNative, _Free>('remy_free');

  factory RemyCore.open() {
    if (Platform.isAndroid) return RemyCore(DynamicLibrary.open('libremy.so'));
    if (Platform.isMacOS) {
      // The library sits beside the app's other frameworks.
      final app = File(Platform.resolvedExecutable).parent.parent.path;
      return RemyCore(DynamicLibrary.open('$app/Frameworks/libremy.dylib'));
    }
    return RemyCore(DynamicLibrary.process());
  }

  static const int maxReplyBytes = 16 << 20;

  final _Alloc _alloc;
  final _Call _call;
  final _Free _free;

  Object? call(String method, [Map<String, Object?> params = const {}]) {
    final request = utf8.encode(
      jsonEncode({'method': method, 'params': params}),
    );
    final input = _alloc(request.length);
    if (input == nullptr) {
      throw const RemyCoreException('internal', _fallbackMessage);
    }
    Pointer<Uint8> output = nullptr;
    try {
      input.asTypedList(request.length).setAll(0, request);
      output = _call(input);
      return _decode(output);
    } finally {
      _free(input);
      if (output != nullptr) {
        _free(output);
      }
    }
  }

  Object? _decode(Pointer<Uint8> output) {
    if (output == nullptr) {
      throw const RemyCoreException('internal', _fallbackMessage);
    }
    var length = 0;
    while (output[length] != 0) {
      if (++length > maxReplyBytes) {
        throw const RemyCoreException('internal', _fallbackMessage);
      }
    }
    final Object? reply;
    try {
      reply = jsonDecode(utf8.decode(output.asTypedList(length)));
    } on FormatException {
      throw const RemyCoreException('internal', _fallbackMessage);
    }
    if (reply is! Map<String, Object?>) {
      throw const RemyCoreException('internal', _fallbackMessage);
    }
    if (reply['ok'] == true) {
      return reply['result'];
    }
    final code = reply['error'];
    final message = reply['message'];
    throw RemyCoreException(
      code is String ? code : 'internal',
      message is String && message.isNotEmpty ? message : _fallbackMessage,
    );
  }

  static const _fallbackMessage =
      'Something went wrong inside Remy. Please try again.';
}
