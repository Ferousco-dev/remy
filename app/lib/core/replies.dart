/// A reply could not be had. [message] is plain enough to show a person.
class ReplyFailure implements Exception {
  const ReplyFailure(this.message);

  final String message;

  @override
  String toString() => 'ReplyFailure';
}

/// One thing said in a chat.
class Turn {
  const Turn({required this.fromUser, required this.text});

  final bool fromUser;
  final String text;
}

/// Something that can answer a chat: the core, or a fake in tests.
abstract class ReplySource {
  /// [provider] is the model's id, [key] its key, [system] the prompt and
  /// [turns] the chat so far, ending with what the person just said.
  Future<String> reply({
    required String provider,
    required String key,
    required String system,
    required List<Turn> turns,
  });
}
