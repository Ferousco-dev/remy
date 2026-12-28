import 'package:flutter_test/flutter_test.dart';
import 'package:remy_app/ui/chats.dart';

void main() {
  test('ChatStore restores conversations with messages', () {
    final store = ChatStore();

    // Simulate restored messages from the database
    final restored = [
      ChatMessage(fromUser: true, text: 'Hello'),
      ChatMessage(fromUser: false, text: 'Hi there!'),
      ChatMessage(fromUser: true, text: 'How are you?'),
    ];

    // Create a chat with id 10 and load messages
    final chat = Chat(10);
    chat.messages.addAll(restored);
    store.addConversation(chat);

    // Verify messages are restored with correct roles and ordering
    expect(store.current.id, 10);
    expect(store.current.messages.length, 3);
    expect(store.current.messages[0].fromUser, isTrue);
    expect(store.current.messages[0].text, 'Hello');
    expect(store.current.messages[1].fromUser, isFalse);
    expect(store.current.messages[1].text, 'Hi there!');
    expect(store.current.messages[2].fromUser, isTrue);
    expect(store.current.messages[2].text, 'How are you?');
  });

  test('ChatStore switching conversations keeps messages separate', () {
    final store = ChatStore();

    // Conversation 1 with messages
    final chat1 = Chat(1);
    chat1.messages.addAll([
      ChatMessage(fromUser: true, text: 'Chat 1 message'),
    ]);
    store.addConversation(chat1);

    // Conversation 2 with different messages
    final chat2 = Chat(2);
    chat2.messages.addAll([
      ChatMessage(fromUser: true, text: 'Chat 2 message'),
    ]);
    store.addConversation(chat2);

    // Switch to conversation 1
    store.open(1);
    expect(store.current.id, 1);
    expect(store.current.messages.length, 1);
    expect(store.current.messages[0].text, 'Chat 1 message');

    // Switch to conversation 2 - messages should not mix
    store.open(2);
    expect(store.current.id, 2);
    expect(store.current.messages.length, 1);
    expect(store.current.messages[0].text, 'Chat 2 message');

    // Switch back to conversation 1 - messages preserved
    store.open(1);
    expect(store.current.id, 1);
    expect(store.current.messages.length, 1);
    expect(store.current.messages[0].text, 'Chat 1 message');
  });

  test('ChatStore new conversation starts empty', () {
    final store = ChatStore();

    // Add a conversation with messages
    final chat1 = Chat(1);
    chat1.messages.addAll([
      ChatMessage(fromUser: true, text: 'Existing message'),
    ]);
    store.addConversation(chat1);

    // Create new conversation
    store.newChat();
    expect(store.current.id, 2);
    expect(store.current.messages.isEmpty, isTrue);

    // Original conversation still has its messages
    store.open(1);
    expect(store.current.messages.length, 1);
    expect(store.current.messages[0].text, 'Existing message');
  });

  test('ChatStore remove conversation updates store', () {
    final store = ChatStore();

    final chat1 = Chat(1);
    chat1.messages.addAll([
      ChatMessage(fromUser: true, text: 'To be deleted'),
    ]);
    store.addConversation(chat1);

    final chat2 = Chat(2);
    store.addConversation(chat2);

    // Remove conversation 1
    expect(store.removeConversation(1), isTrue);
    expect(store.chats.length, 1);
    expect(store.chats.first.id, 2);

    // Removing non-existent returns false
    expect(store.removeConversation(99), isFalse);
  });
}