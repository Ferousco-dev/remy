import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'attach_sheet.dart';
import 'choices.dart';
import 'icons.dart';
import 'picker_sheet.dart';
import 'pressable.dart';
import 'tokens.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  bool _sheetOpen = false;
  bool _attachOpen = false;
  final Set<String> _connectorsOn = {...connectorsOnAtStart};
  String _modelId = modelChoices.first.id;
  Effort _effort = Effort.standard;
  String _announcement = '';

  ModelChoice get _model => modelChoices.firstWhere((m) => m.id == _modelId);

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _openSheet() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _sheetOpen = true);
  }

  void _openAttach() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _attachOpen = true);
  }

  void _setConnector(String id, bool on) {
    final name = connectorChoices.firstWhere((c) => c.id == id).name;
    setState(() {
      if (on) {
        _connectorsOn.add(id);
      } else {
        _connectorsOn.remove(id);
      }
      _announcement = '$name ${on ? 'on' : 'off'}';
    });
  }

  void _pickModel(String id) {
    if (id == _modelId) return;
    setState(() {
      _modelId = id;
      _announcement = 'Model set to ${_model.name}';
    });
  }

  void _pickEffort(Effort effort) {
    if (effort == _effort) return;
    setState(() {
      _effort = effort;
      _announcement = 'Effort set to ${effort.label}';
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: RemyColors.screen,
        body: Stack(
          children: [
            Positioned.fill(
              child: ExcludeSemantics(
                excluding: _sheetOpen || _attachOpen,
                child: SafeArea(
                  child: Column(
                    children: [
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
                          children: const [
                            Center(child: RemyAvatar(size: 96)),
                            SizedBox(height: 16),
                            Text(
                              'Hi, I\'m Remy',
                              textAlign: TextAlign.center,
                              style: RemyText.greeting,
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                        child: _Composer(
                          input: _input,
                          modelName: _model.name,
                          onOpenModels: _openSheet,
                          onOpenAttach: _openAttach,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: PickerSheet(
                open: _sheetOpen,
                onClose: () => setState(() => _sheetOpen = false),
                modelId: _modelId,
                effort: _effort,
                onModel: _pickModel,
                onEffort: _pickEffort,
              ),
            ),
            Positioned.fill(
              child: AttachSheet(
                open: _attachOpen,
                onClose: () => setState(() => _attachOpen = false),
                connectorsOn: _connectorsOn,
                onConnector: _setConnector,
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              width: 1,
              height: 1,
              child: Semantics(liveRegion: true, label: _announcement),
            ),
          ],
        ),
      ),
    );
  }
}

/// Remy's picture. The only place the artwork is used, so swapping it for the
/// owner's final character is one change.
class RemyAvatar extends StatelessWidget {
  const RemyAvatar({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: Image.asset(
        'assets/remy_avatar.jpg',
        width: size,
        height: size,
        fit: BoxFit.cover,
        semanticLabel: 'Remy',
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.input,
    required this.modelName,
    required this.onOpenModels,
    required this.onOpenAttach,
  });

  final TextEditingController input;
  final String modelName;
  final VoidCallback onOpenModels;
  final VoidCallback onOpenAttach;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: RemyColors.card,
        border: Border.all(color: RemyColors.cardBorder),
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: RemyColors.shadowHair,
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
          BoxShadow(
            color: RemyColors.shadowCard,
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 15, 10, 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: TextField(
                controller: input,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                cursorColor: RemyColors.brand,
                style: RemyText.body,
                decoration: InputDecoration.collapsed(
                  hintText: 'Ask Remy anything',
                  hintStyle: RemyText.body.copyWith(color: RemyColors.text2),
                ),
              ),
            ),
            const SizedBox(height: 15),
            Row(
              children: [
                Pressable(
                  key: const Key('attach-button'),
                  label: 'Add to chat',
                  radius: BorderRadius.circular(22),
                  onTap: onOpenAttach,
                  builder: (context, pressed) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: _Circle(
                      size: 30,
                      border: RemyColors.hairline,
                      fill: pressed ? RemyColors.pressed : null,
                      child: const RemyIcon(
                        RemyIcons.add,
                        size: 16,
                        color: RemyColors.icon,
                        stroke: 1.2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Pressable(
                      key: const Key('model-chip'),
                      label: 'Model, $modelName',
                      radius: BorderRadius.circular(15),
                      onTap: onOpenModels,
                      builder: (context, pressed) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 30),
                          padding: const EdgeInsets.fromLTRB(10, 0, 8, 0),
                          decoration: BoxDecoration(
                            color: pressed ? RemyColors.pressed : null,
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  modelName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: RemyText.small,
                                ),
                              ),
                              const SizedBox(width: 3),
                              const RemyIcon(
                                RemyIcons.arrowDown,
                                size: 12,
                                color: RemyColors.text,
                                stroke: 1,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Voice and send are drawn but not wired up yet.
                const ExcludeSemantics(
                  child: SizedBox(
                    width: 30,
                    height: 30,
                    child: Center(
                      child: RemyIcon(
                        RemyIcons.mic,
                        size: 19,
                        color: RemyColors.icon,
                        stroke: 1.35,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const ExcludeSemantics(
                  child: _Circle(
                    size: 28,
                    fill: RemyColors.send,
                    child: RemyIcon(
                      RemyIcons.arrowUp,
                      size: 16,
                      color: RemyColors.onSend,
                      stroke: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Circle extends StatelessWidget {
  const _Circle({
    required this.size,
    required this.child,
    this.fill,
    this.border,
  });

  final double size;
  final Widget child;
  final Color? fill;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: border == null ? null : Border.all(color: border!),
      ),
      child: child,
    );
  }
}
