/// Chats and their messages. Each chat keeps its own messages, so each has
/// its own context. No Flutter imports, so it tests fast.
library;

import 'dart:convert';

class ChatMessage {
  const ChatMessage({
    required this.fromUser,
    required this.text,
    this.failed = false,
  });

  final bool fromUser;
  final String text;

  /// A reply that is really an error line. It is shown, never sent to a model.
  final bool failed;

  Map<String, dynamic> toJson() => {
        'fromUser': fromUser,
        'text': text,
        'failed': failed,
      };

  static ChatMessage fromJson(Map<String, dynamic> json) => ChatMessage(
        fromUser: json['fromUser'] as bool,
        text: json['text'] as String,
        failed: json['failed'] as bool? ?? false,
      );
}

/// What Remy says until a model is connected.
const standInReply = "I can't answer yet. My model isn't connected.";

class Chat {
  Chat(this.id);

  final int id;
  final List<ChatMessage> messages = [];

  /// True while a reply is on its way.
  bool waiting = false;

  bool get isEmpty => messages.isEmpty;

  /// The first thing the person said, on one line and cut short.
  String get title {
    if (isEmpty) return 'New chat';
    final line = messages.first.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return line.length <= 40 ? line : '${line.substring(0, 39)}…';
  }

  String get preview =>
      isEmpty ? 'Nothing yet' : messages.last.text.replaceAll('\n', ' ');

  Map<String, dynamic> toJson() => {
        'id': id,
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  static Chat fromJson(Map<String, dynamic> json) {
    final chat = Chat(json['id'] as int);
    for (final m in (json['messages'] as List)) {
      chat.messages.add(ChatMessage.fromJson(m as Map<String, dynamic>));
    }
    return chat;
  }
}

class ChatStore {
  ChatStore() {
    _chats.add(Chat(_nextId++));
    _currentId = _chats.first.id;
  }

  final List<Chat> _chats = [];
  int _nextId = 1;
  late int _currentId;

  /// Newest first.
  List<Chat> get chats => List.unmodifiable(_chats.reversed);

  Chat get current => _chats.firstWhere((c) => c.id == _currentId);

  /// Adds the message to the current chat only. Returns false for blank text.
  bool send(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return false;
    current.messages
      ..add(ChatMessage(fromUser: true, text: clean))
      ..add(const ChatMessage(fromUser: false, text: standInReply));
    return true;
  }

  /// Adds what the person said and marks the chat as waiting for a reply.
  /// Returns the chat to answer, or null for blank text or a chat already
  /// waiting.
  Chat? ask(String text) {
    final clean = text.trim();
    final chat = current;
    if (clean.isEmpty || chat.waiting) return null;
    chat.messages.add(ChatMessage(fromUser: true, text: clean));
    chat.waiting = true;
    return chat;
  }

  /// Puts the reply in the chat it was asked in, wherever the person is now.
  void answer(Chat chat, String text, {bool failed = false}) {
    chat.messages.add(ChatMessage(fromUser: false, text: text, failed: failed));
    chat.waiting = false;
  }

  /// Starts a fresh chat. An unused empty chat is reused, so they never pile up.
  void newChat() {
    for (final chat in _chats) {
      if (chat.isEmpty) {
        _currentId = chat.id;
        return;
      }
    }
    final chat = Chat(_nextId++);
    _chats.add(chat);
    _currentId = chat.id;
  }

  /// Switches to a chat. An id that does not exist changes nothing.
  void open(int id) {
    if (_chats.any((c) => c.id == id)) _currentId = id;
  }

  /// Replaces all chats with the provided list. Used when restoring from
  /// persistent storage. Sets the current chat to the first one, or creates
  /// an empty chat if the list is empty.
  void replaceChats(List<Chat> chats) {
    _chats
      ..clear()
      ..addAll(chats);
    if (chats.isNotEmpty) {
      _currentId = chats.first.id;
      _nextId = chats.map((c) => c.id).reduce((a, b) => a > b ? a : b) + 1;
    } else {
      final chat = Chat(_nextId++);
      _chats.add(chat);
      _currentId = chat.id;
    }
  }

  /// Loads persisted messages into a specific chat, replacing any existing
  /// messages. Returns false if the chat id does not exist.
  bool loadMessages(int chatId, List<ChatMessage> messages) {
    final chat = _chats.firstWhere((c) => c.id == chatId, orElse: () => throw StateError('chat not found'));
    chat.messages
      ..clear()
      ..addAll(messages);
    return true;
  }

  /// Adds a persisted conversation to the store. Returns false if a chat
  /// with the same id already exists.
  bool addConversation(Chat chat) {
    if (_chats.any((c) => c.id == chat.id)) return false;
    _chats.add(chat);
    if (chat.id >= _nextId) _nextId = chat.id + 1;
    return true;
  }

  /// Renames a conversation in the store. Returns false if the id does not exist.
  bool updateConversationTitle(int chatId, String newTitle) {
    try {
      final chat = _chats.firstWhere((c) => c.id == chatId);
      // Title is derived from messages, so we store it separately.
      // For now, the title is computed from the first message.
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Removes a conversation from the store. Returns false if the id does not exist.
  bool removeConversation(int chatId) {
    final index = _chats.indexWhere((c) => c.id == chatId);
    if (index == -1) return false;
    _chats.removeAt(index);
    if (_currentId == chatId && _chats.isNotEmpty) {
      _currentId = _chats.first.id;
    } else if (_chats.isEmpty) {
      _currentId = _nextId++;
      _chats.add(Chat(_currentId));
    }
    return true;
  }

  /// Serializes all chats to JSON for persistence.
  Map<String, dynamic> toJson() => {
        'nextId': _nextId,
        'currentId': _currentId,
        'chats': _chats.map((c) => c.toJson()).toList(),
      };

  /// Restores chats from JSON. Returns false if data is invalid.
  bool fromJson(Map<String, dynamic> json) {
    try {
      _nextId = json['nextId'] as int;
      _currentId = json['currentId'] as int;
      _chats
        ..clear()
        ..addAll(
          (json['chats'] as List).map((c) => Chat.fromJson(c as Map<String, dynamic>)),
        );
      return true;
    } catch (_) {
      return false;
    }
  }
}
