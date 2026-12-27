import 'package:flutter/foundation.dart';

import 'persona.dart';

/// What the person has set up. Kept in memory only for now.
class RemySettings extends ChangeNotifier {
  String _name = '';
  String _persona = defaultPersona;
  String _memory = '';
  final Set<String> _connected = {};

  String get name => _name;
  String get persona => _persona;
  String get memory => _memory;

  /// Ids of the cloud models whose key has been added.
  Set<String> get connected => Set.unmodifiable(_connected);

  String get systemPrompt =>
      buildSystemPrompt(persona: _persona, name: _name, memory: _memory);

  void setName(String value) {
    _name = value.trim();
    notifyListeners();
  }

  /// A blank persona goes back to the one Remy ships with.
  void setPersona(String value) {
    _persona = value.trim().isEmpty ? defaultPersona : value.trim();
    notifyListeners();
  }

  void setMemory(String value) {
    _memory = value.trim();
    notifyListeners();
  }

  /// Marks a model as connected. The key itself is never kept here.
  void connect(String id) {
    _connected.add(id);
    notifyListeners();
  }

  void disconnect(String id) {
    _connected.remove(id);
    notifyListeners();
  }
}
