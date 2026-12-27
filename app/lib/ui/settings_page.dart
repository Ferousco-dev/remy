import 'package:flutter/material.dart' show InputDecoration, TextField;
import 'package:flutter/services.dart' show TextCapitalization;
import 'package:flutter/widgets.dart';

import '../core/key_vault.dart';
import 'brand_mark.dart';
import 'choices.dart';
import 'icons.dart';
import 'page.dart';
import 'persona.dart';
import 'pressable.dart';
import 'settings.dart';
import 'sheet.dart';
import 'tokens.dart';

/// Your name, the cloud models, and what Remy is told about himself and you.
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.settings,
    required this.vault,
    this.focusModel,
  });

  final RemySettings settings;
  final KeyVault vault;

  /// A cloud model whose key row starts open.
  final String? focusModel;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final _name = TextEditingController(text: widget.settings.name);
  final _keyInput = TextEditingController();
  late String? _expanded = widget.focusModel;
  String? _keyError;

  @override
  void dispose() {
    // A half-typed key never outlives the page.
    _keyInput.clear();
    _keyInput.dispose();
    _name.dispose();
    super.dispose();
  }

  void _tapModel(ModelChoice model) {
    setState(() {
      final open = _expanded != model.id;
      _keyInput.clear();
      _keyError = null;
      _expanded = open ? model.id : null;
    });
  }

  Future<void> _connect(ModelChoice model) async {
    final key = _keyInput.text.trim();
    if (key.isEmpty) return;
    // The key goes straight to the vault. Nothing else keeps a copy.
    _keyInput.clear();
    try {
      await widget.vault.save(model.id, key);
    } on KeyVaultFailure catch (e) {
      if (mounted) setState(() => _keyError = e.message);
      return;
    }
    if (!mounted) return;
    setState(() {
      _expanded = null;
      _keyError = null;
    });
    widget.settings.connect(model.id);
  }

  Future<void> _remove(ModelChoice model) async {
    try {
      await widget.vault.delete(model.id);
    } on KeyVaultFailure {
      // Nothing was kept, so there is nothing to remove.
    }
    widget.settings.disconnect(model.id);
  }

  void _edit({
    required String title,
    required String initial,
    required String hint,
    required String note,
    required String clearLabel,
    required String clearTo,
    required ValueChanged<String> onSave,
  }) {
    Navigator.of(context).push(
      remyRoute<void>(
        TextEditPage(
          title: title,
          initial: initial,
          hint: hint,
          note: note,
          clearLabel: clearLabel,
          clearTo: clearTo,
          onSave: onSave,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => RemyPage(
        title: 'Settings',
        children: [
          const SectionLabel('You'),
          SheetGroup(
            children: [
              SheetRowBox(
                vertical: 12,
                children: [
                  const Text('Name', style: RemyText.body),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextField(
                      key: const Key('settings-name'),
                      controller: _name,
                      textAlign: TextAlign.end,
                      textCapitalization: TextCapitalization.words,
                      cursorColor: RemyColors.brand,
                      style: RemyText.body,
                      onChanged: settings.setName,
                      decoration: InputDecoration.collapsed(
                        hintText: 'What Remy calls you',
                        hintStyle: RemyText.body.copyWith(
                          color: RemyColors.text2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SectionLabel('Cloud models'),
          SheetGroup(
            children: [
              for (final model in modelChoices.where((m) => m.needsKey))
                _ModelKeyRow(
                  model: model,
                  connected: settings.connected.contains(model.id),
                  expanded: _expanded == model.id,
                  keyInput: _keyInput,
                  onTap: () => _tapModel(model),
                  onConnect: () => _connect(model),
                  onRemove: () => _remove(model),
                  error: _expanded == model.id ? _keyError : null,
                ),
            ],
          ),
          const _Note(
            'Optional. Remy works on this phone without them. A cloud model '
            'adds pictures and voice notes.',
          ),
          const SectionLabel('Remy'),
          SheetGroup(
            children: [
              _LinkRow(
                key: const Key('settings-persona'),
                name: 'Persona',
                value: settings.persona == defaultPersona
                    ? 'Default'
                    : 'Edited',
                onTap: () => _edit(
                  title: 'Persona',
                  initial: settings.persona,
                  hint: 'How Remy should behave',
                  note: 'Remy reads this before every chat.',
                  clearLabel: 'Reset to default',
                  clearTo: defaultPersona,
                  onSave: settings.setPersona,
                ),
              ),
              _LinkRow(
                key: const Key('settings-memory'),
                name: 'Memory',
                value: wordCount(settings.memory),
                onTap: () => _edit(
                  title: 'Memory',
                  initial: settings.memory,
                  hint: 'Paste what another AI remembers about you',
                  note:
                      'To import, ask your other AI for everything it '
                      'remembers about you and paste it here. With a cloud '
                      'model, Remy sends this along with your messages.',
                  clearLabel: 'Forget everything',
                  clearTo: '',
                  onSave: settings.setMemory,
                ),
              ),
            ],
          ),
          const _Note(
            'Keys stay in this device\'s secure store. Your name, persona and '
            'memory are lost when the app closes, for now.',
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Text(text, style: RemyText.footnote),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    super.key,
    required this.name,
    required this.value,
    required this.onTap,
  });

  final String name;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      label: '$name, $value',
      radius: BorderRadius.circular(20),
      onTap: onTap,
      builder: (context, pressed) => SheetRowBox(
        vertical: 12,
        children: [
          Expanded(child: SheetRowLabel(name, pressed: pressed)),
          Text(value, style: RemyText.body.copyWith(color: RemyColors.text2)),
          const SizedBox(width: 4),
          const RemyIcon(
            RemyIcons.arrowRight,
            size: 16,
            color: RemyColors.text2,
            stroke: 1.5,
          ),
        ],
      ),
    );
  }
}

class _ModelKeyRow extends StatelessWidget {
  const _ModelKeyRow({
    required this.model,
    required this.connected,
    required this.expanded,
    required this.keyInput,
    required this.onTap,
    required this.onConnect,
    required this.onRemove,
    required this.error,
  });

  final ModelChoice model;
  final bool connected;
  final bool expanded;
  final TextEditingController keyInput;
  final VoidCallback onTap;
  final VoidCallback onConnect;
  final VoidCallback onRemove;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          key: Key('settings-model-${model.id}'),
          label: connected
              ? 'Remove ${model.name}'
              : '${model.name}, not connected',
          radius: BorderRadius.circular(20),
          onTap: connected ? onRemove : onTap,
          builder: (context, pressed) => SheetRowBox(
            minHeight: 61,
            vertical: 10,
            children: [
              BrandMark(id: model.id, name: model.name),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SheetRowLabel(model.name, pressed: pressed),
                    const SizedBox(height: 2),
                    Text(
                      connected ? 'Connected' : 'Not connected',
                      style: RemyText.blurb,
                    ),
                  ],
                ),
              ),
              Text(
                connected ? 'Remove' : (expanded ? 'Cancel' : 'Add key'),
                style: RemyText.small.copyWith(color: RemyColors.text2),
              ),
            ],
          ),
        ),
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : RemyMotion.expand,
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: !connected && expanded
              ? _KeyForm(
                  model: model,
                  input: keyInput,
                  onConnect: onConnect,
                  error: error,
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// Where a cloud model's key is pasted. The text is hidden as it is typed.
class _KeyForm extends StatelessWidget {
  const _KeyForm({
    required this.model,
    required this.input,
    required this.onConnect,
    required this.error,
  });

  final ModelChoice model;
  final TextEditingController input;
  final VoidCallback onConnect;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: const BoxDecoration(
              color: RemyColors.field,
              borderRadius: BorderRadius.all(Radius.circular(12)),
            ),
            child: TextField(
              key: Key('key-field-${model.id}'),
              controller: input,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              cursorColor: RemyColors.brand,
              style: RemyText.body,
              decoration: InputDecoration.collapsed(
                hintText: 'Paste your ${model.name} API key',
                hintStyle: RemyText.body.copyWith(color: RemyColors.text2),
              ),
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(error!, style: RemyText.footnote),
              ),
            ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: input,
              builder: (context, value, _) {
                final ready = value.text.trim().isNotEmpty;
                return RemyTextButton(
                  key: Key('key-connect-${model.id}'),
                  text: 'Connect',
                  label: 'Connect ${model.name}',
                  onTap: ready ? onConnect : null,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// A page with one large text box, a Save button and one way to clear it.
class TextEditPage extends StatefulWidget {
  const TextEditPage({
    super.key,
    required this.title,
    required this.initial,
    required this.hint,
    required this.note,
    required this.clearLabel,
    required this.clearTo,
    required this.onSave,
  });

  final String title;
  final String initial;
  final String hint;
  final String note;
  final String clearLabel;
  final String clearTo;
  final ValueChanged<String> onSave;

  @override
  State<TextEditPage> createState() => _TextEditPageState();
}

class _TextEditPageState extends State<TextEditPage> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RemyPage(
      title: widget.title,
      trailing: RemyTextButton(
        key: const Key('edit-save'),
        text: 'Save',
        label: 'Save ${widget.title}',
        onTap: () {
          widget.onSave(_text.text);
          Navigator.of(context).pop();
        },
      ),
      children: [
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            color: RemyColors.group,
            borderRadius: BorderRadius.all(Radius.circular(20)),
          ),
          child: TextField(
            key: const Key('edit-field'),
            controller: _text,
            minLines: 8,
            maxLines: null,
            cursorColor: RemyColors.brand,
            style: RemyText.body,
            decoration: InputDecoration.collapsed(
              hintText: widget.hint,
              hintStyle: RemyText.body.copyWith(color: RemyColors.text2),
            ),
          ),
        ),
        _Note(widget.note),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: Pressable(
            key: const Key('edit-clear'),
            radius: BorderRadius.circular(16),
            onTap: () => _text.text = widget.clearTo,
            builder: (context, pressed) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Opacity(
                opacity: pressed ? 0.5 : 1,
                child: Text(
                  widget.clearLabel,
                  style: RemyText.small.copyWith(color: RemyColors.brand),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
