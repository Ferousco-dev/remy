import 'package:flutter/services.dart';

/// A key could not be kept or read. [message] is plain enough to show.
class KeyVaultFailure implements Exception {
  const KeyVaultFailure(this.message);

  final String message;

  @override
  String toString() => 'KeyVaultFailure';
}

/// Where model keys live. Nothing else in the app holds a key.
abstract class KeyVault {
  Future<void> save(String id, String key);
  Future<String?> read(String id);
  Future<bool> has(String id);
  Future<void> delete(String id);
}

/// Keeps keys only while the app is open. For tests and the browser preview.
class MemoryKeyVault implements KeyVault {
  final Map<String, String> _keys = {};

  @override
  Future<void> save(String id, String key) async => _keys[id] = key;

  @override
  Future<String?> read(String id) async => _keys[id];

  @override
  Future<bool> has(String id) async => _keys.containsKey(id);

  @override
  Future<void> delete(String id) async => _keys.remove(id);
}

/// Keeps keys in the device's own secure store (the keychain on Apple
/// devices). If the device has no secure store wired up, it refuses instead
/// of falling back to somewhere unsafe.
class DeviceKeyVault implements KeyVault {
  const DeviceKeyVault();

  static const _channel = MethodChannel('remy/keys');
  static const _failure = KeyVaultFailure(
    'Keys cannot be kept safely on this device yet.',
  );

  Future<T?> _ask<T>(String method, Map<String, String> args) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException {
      throw _failure;
    } on MissingPluginException {
      throw _failure;
    }
  }

  @override
  Future<void> save(String id, String key) =>
      _ask<bool>('save', {'id': id, 'key': key});

  @override
  Future<String?> read(String id) => _ask<String>('read', {'id': id});

  @override
  Future<bool> has(String id) async =>
      await _ask<bool>('has', {'id': id}) ?? false;

  @override
  Future<void> delete(String id) => _ask<bool>('delete', {'id': id});
}
