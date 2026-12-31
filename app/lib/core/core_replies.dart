import 'dart:ffi';
import 'dart:isolate';

import 'remy_core.dart';
import 'replies.dart';

/// Sets the database path on the Go core.
void setDbPath(RemyCore core, String path) {
  core.call('set_db_path', {'path': path});
}

/// Saves a conversation to the database.
void saveConversation(RemyCore core, Map<String, Object?> params) {
  core.call('save_conversation', params);
}

/// Loads a conversation from the database.
Map<String, Object?> loadConversation(RemyCore core, String conversationId) {
  final result = core.call('load_conversation', {'conversation_id': conversationId});
  return result is Map ? Map<String, Object?>.from(result) : {};
}

/// Lists conversations for a user.
List<Map<String, Object?>> listConversations(RemyCore core, String userId) {
  final result = core.call('list_conversations', {'user_id': userId});
  return result is List ? result.cast<Map<String, Object?>>() : [];
}

/// Renames a conversation.
void renameConversation(RemyCore core, String conversationId, String newTitle) {
  core.call('rename_conversation', {
    'conversation_id': conversationId,
    'new_title': newTitle,
  });
}

/// Archives a conversation.
void archiveConversation(RemyCore core, String conversationId) {
  core.call('archive_conversation', {'conversation_id': conversationId});
}

/// Deletes a conversation.
void deleteConversation(RemyCore core, String conversationId) {
  core.call('delete_conversation', {'conversation_id': conversationId});
}

/// Saves a single message to a conversation.
void saveMessage(RemyCore core, Map<String, Object?> params) {
  core.call('save_message', params);
}

/// Loads all messages for a conversation.
List<Map<String, Object?>> loadMessages(RemyCore core, String conversationId) {
  final result = core.call('load_messages', {'conversation_id': conversationId});
  return result is List ? result.cast<Map<String, Object?>>() : [];
}

/// Answers through the Go core. Each call runs on its own isolate, because a
/// call into the core blocks until the whole reply is back.
class CoreReplies implements ReplySource {
  const CoreReplies({this.libraryPath, this.address});

  /// Where the core library is. Null means the usual place for this device.
  final String? libraryPath;

  /// For tests: a stand-in model server on this device. The core refuses any
  /// address that is not on this device.
  final String? address;

  RemyCore? _core;

  RemyCore get core => _getCore();

  RemyCore _getCore() {
    if (_core == null) {
      _core = libraryPath == null
          ? RemyCore.open()
          : RemyCore(DynamicLibrary.open(libraryPath!));
    }
    return _core!;
  }

  @override
  Future<String> reply({
    required String provider,
    required String key,
    required String system,
    required List<Turn> turns,
  }) async {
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
        final core = _getCore();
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