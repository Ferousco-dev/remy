import 'package:flutter/foundation.dart' show kIsWeb;

import 'key_vault.dart';
import 'no_replies.dart' if (dart.library.ffi) 'core_replies.dart';
import 'replies.dart';

/// The real reply source for this device, or null where the core cannot run.
ReplySource? createReplies() => platformReplies();

/// The real key store for this device. A browser has no safe place, so keys
/// there last only until the page closes.
KeyVault createVault() => kIsWeb ? MemoryKeyVault() : const DeviceKeyVault();
