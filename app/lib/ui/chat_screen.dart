import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/core_replies.dart';
import '../core/key_vault.dart';
import '../core/replies.dart';
import 'attach_sheet.dart';
import 'chats.dart';
import 'chats_page.dart';
import 'choices.dart';
import 'icons.dart';
import 'page.dart';
import 'picker_sheet.dart';
import 'pressable.dart';
import 'profile_page.dart';
import 'settings.dart';
import 'settings_page.dart';
import 'tokens.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.replies, this.vault});

  /// What answers a chat on a cloud model. Null where the core cannot run.
  final ReplySource? replies;

  /// Where keys are kept. Null means only while the app is open.
  final KeyVault? vault;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen>
    with SingleTickerProviderStateMixin {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _store = ChatStore();

  /// 0 while the chat is empty and Remy sits in the middle, 1 once there are
  /// messages and Remy has moved up into the header.
  late final AnimationController _hero = AnimationController(
    vsync: this,
    duration: RemyMotion.heroMove,
  );
  bool _sheetOpen = false;
  bool _attachOpen = false;
  final Set<String> _connectorsOn = {...connectorsOnAtStart};
  final _settings = RemySettings();
  late final KeyVault _vault = widget.vault ?? MemoryKeyVault();
  String _modelId = modelChoices.first.id;
  Effort _effort = Effort.standard;
  String _announcement = '';

  ModelChoice get _model => modelChoices.firstWhere((m) => m.id == _modelId);

  @override
  void initState() {
    super.initState();
    _settings.addListener(_settingsChanged);
    _loadConnected();
    _loadPersistedChats();
  }

  Future<void> _loadPersistedChats() async {
    final core = widget.replies as CoreReplies?;
    if (core == null) return;

    try {
      final convs = listConversations(core.core, 'default_user');
      final chats = <Chat>[];
      for (final conv in convs) {
        final id = conv['id'] as String?;
        if (id == null) continue;

        final chatId = int.tryParse(id);
        if (chatId == null) continue;

        // Load messages for this conversation
        final msgs = loadMessages(core.core, id);
        final messages = <ChatMessage>[];
        for (final m in msgs) {
          final role = m['role'] as String?;
          final content = m['content'] as String?;
          if (role == null || content == null) continue;
          messages.add(ChatMessage(
            fromUser: role == 'user',
            text: content,
          ));
        }

        final chat = Chat(chatId);
        chat.messages.addAll(messages);
        chats.add(chat);
      }

      // Replace the initial empty chat with persisted conversations,
      // or keep a single empty chat if none exist.
      _store.replaceChats(chats);
    } catch (_) {
      // Database errors should not crash the app; fall back to in-memory chats.
    }
  }

  @override
  void dispose() {
    _settings.dispose();
    _input.dispose();
    _scroll.dispose();
    _hero.dispose();
    super.dispose();
  }

  void _openSheet() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _sheetOpen = true);
  }

  void _syncHero() {
    final target = _store.current.isEmpty ? 0.0 : 1.0;
    if (MediaQuery.disableAnimationsOf(context)) {
      _hero.value = target;
    } else if (target == 1) {
      _hero.animateTo(1, curve: RemyMotion.page);
    } else {
      _hero.animateBack(0, curve: RemyMotion.page);
    }
  }

  /// A model counts as connected when the vault already holds its key.
  Future<void> _loadConnected() async {
    for (final model in modelChoices.where((m) => m.needsKey)) {
      try {
        if (await _vault.has(model.id) && mounted) _settings.connect(model.id);
      } on KeyVaultFailure {
        return;
      }
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _send() async {
    if (_store.current.waiting) return;
    if (!_cloud) {
      if (!_store.send(_input.text)) return;
      _input.clear();
      setState(() => _announcement = 'Remy: $standInReply');
      _syncHero();
      _scrollToEnd();
      return;
    }
    final chat = _store.ask(_input.text);
    if (chat == null) return;
    final provider = _modelId;
    final name = _model.name;
    _input.clear();
    setState(() => _announcement = 'Remy is thinking');
    _syncHero();
    _scrollToEnd();

    String text;
    var failed = false;
    try {
      final source = widget.replies;
      if (source == null) {
        throw ReplyFailure('$name only works in the app, not in this preview.');
      }
      final key = await _vault.read(provider);
      if (key == null) {
        throw ReplyFailure('Add your $name key in Settings first.');
      }
      text = await source.reply(
        provider: provider,
        key: key,
        system: _settings.systemPrompt,
        turns: [
          for (final m in chat.messages)
            if (!m.failed) Turn(fromUser: m.fromUser, text: m.text),
        ],
      );
    } on ReplyFailure catch (e) {
      text = e.message;
      failed = true;
    } on KeyVaultFailure catch (e) {
      text = e.message;
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _store.answer(chat, text, failed: failed);
      _announcement = 'Remy: $text';
    });
    _scrollToEnd();
    _persistChat();
  }

  void _persistChat() {
    final core = widget.replies as CoreReplies?;
    if (core == null) return;
    final chat = _store.current;
    saveConversation(core.core, {
      'conversation_id': chat.id.toString(),
      'title': chat.title,
      'user_id': 'default_user',
      'messages': chat.messages.map((m) => m.toJson()).toList(),
    });
    for (final m in chat.messages) {
      saveMessage(core.core, {
        'conversation_id': chat.id.toString(),
        'role': m.fromUser ? 'user' : 'assistant',
        'content': m.text,
      });
    }
  }

  void _newChat() {
    setState(() {
      _store.newChat();
      _announcement = 'New chat';
    });
    _syncHero();
    _persistChat();
  }

  void _openChat(int id) {
    setState(() => _store.open(id));
    _syncHero();
    _loadMessagesForChat(id);
  }

  Future<void> _loadMessagesForChat(int id) async {
    final core = widget.replies as CoreReplies?;
    if (core == null) return;

    try {
      final msgs = loadMessages(core.core, id.toString());
      final messages = <ChatMessage>[];
      for (final m in msgs) {
        final role = m['role'] as String?;
        final content = m['content'] as String?;
        if (role == null || content == null) continue;
        messages.add(ChatMessage(
          fromUser: role == 'user',
          text: content,
        ));
      }
      if (!mounted) return;
      setState(() {
        _store.loadMessages(id, messages);
      });
    } catch (_) {
      // Database errors should not crash the app.
    }
  }

  void _showProfile() {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push(
      remyRoute<void>(
        ListenableBuilder(
          listenable: _settings,
          builder: (context, _) => ProfilePage(
            modelName: _model.name,
            effortLabel: _effort.label,
            connectorsOn: _connectorsOn.length,
            onSettings: _showSettings,
          ),
        ),
      ),
    );
  }

  /// Opens Settings. With [focus], that model's key row starts open, and the
  /// model is picked if it gets connected there.
  Future<void> _showSettings({String? focus}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.of(context).push(
      remyRoute<void>(
        SettingsPage(settings: _settings, vault: _vault, focusModel: focus),
      ),
    );
    if (!mounted || focus == null) return;
    if (_settings.connected.contains(focus)) _pickModel(focus);
  }

  void _settingsChanged() {
    setState(() {
      // A model whose key was removed cannot stay picked.
      if (_model.needsKey && !_settings.connected.contains(_modelId)) {
        _modelId = modelChoices.first.id;
      }
    });
  }

  String get _greeting => _settings.name.isEmpty
      ? 'Hi, I\'m Remy'
      : 'Hi ${_settings.name}, I\'m Remy';

  void _showChats() {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push(
      remyRoute<void>(
        Builder(
          builder: (page) => ChatsPage(
            chats: _store.chats,
            currentId: _store.current.id,
            onOpen: (id) {
              _openChat(id);
              Navigator.of(page).pop();
            },
            onNew: () {
              _newChat();
              Navigator.of(page).pop();
            },
          ),
        ),
      ),
    );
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

  /// True when the model in use can take pictures and voice notes.
  bool get _cloud => _model.needsKey && _settings.connected.contains(_modelId);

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
                        child: _ChatBody(
                          chat: _store.current,
                          greeting: _greeting,
                          hero: _hero,
                          scroll: _scroll,
                          onProfile: _showProfile,
                          onChats: _showChats,
                          onNew: _newChat,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                        child: _Composer(
                          input: _input,
                          modelName: _model.name,
                          onOpenModels: _openSheet,
                          onOpenAttach: _openAttach,
                          onSend: _send,
                          busy: _store.current.waiting,
                          cloud: _cloud,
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
                connected: _settings.connected,
                onSetup: (id) {
                  setState(() => _sheetOpen = false);
                  _showSettings(focus: id);
                },
              ),
            ),
            Positioned.fill(
              child: AttachSheet(
                open: _attachOpen,
                onClose: () => setState(() => _attachOpen = false),
                connectorsOn: _connectorsOn,
                onConnector: _setConnector,
                cloud: _cloud,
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
    required this.onSend,
    required this.busy,
    required this.cloud,
  });

  final TextEditingController input;
  final String modelName;
  final VoidCallback onOpenModels;
  final VoidCallback onOpenAttach;
  final VoidCallback onSend;
  final bool busy;
  final bool cloud;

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
                // Voice is drawn but not wired up yet. It is dim until a cloud
                // model is in use.
                ExcludeSemantics(
                  child: Opacity(
                    key: const Key('voice-button'),
                    opacity: cloud ? 1 : 0.35,
                    child: const SizedBox(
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
                ),
                const SizedBox(width: 6),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: input,
                  builder: (context, value, _) {
                    final ready = value.text.trim().isNotEmpty && !busy;
                    return Pressable(
                      key: const Key('send-button'),
                      label: 'Send',
                      radius: BorderRadius.circular(22),
                      onTap: ready ? onSend : null,
                      builder: (context, pressed) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Opacity(
                          opacity: ready ? (pressed ? 0.7 : 1) : 0.45,
                          child: const _Circle(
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
                      ),
                    );
                  },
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

/// The area above the composer: the header buttons, Remy, and the messages.
/// Remy sits big in the middle of an empty chat and moves up beside the menu
/// once the chat has messages.
class _ChatBody extends StatelessWidget {
  const _ChatBody({
    required this.chat,
    required this.greeting,
    required this.hero,
    required this.scroll,
    required this.onProfile,
    required this.onChats,
    required this.onNew,
  });

  final Chat chat;
  final String greeting;
  final Animation<double> hero;
  final ScrollController scroll;
  final VoidCallback onProfile;
  final VoidCallback onChats;
  final VoidCallback onNew;

  static const double _bar = 56;
  static const double _big = 96;
  static const double _small = 32;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => AnimatedBuilder(
        animation: hero,
        builder: (context, _) {
          final t = hero.value.clamp(0.0, 1.0);
          final size = _big + (_small - _big) * t;
          final left = (box.maxWidth - _big) / 2 * (1 - t) + 56 * t;
          final top = 48 * (1 - t) + (_bar - _small) / 2 * t;
          return Stack(
            children: [
              if (!chat.isEmpty)
                Positioned.fill(
                  child: Opacity(
                    opacity: t,
                    child: ListView.builder(
                      controller: scroll,
                      padding: const EdgeInsets.fromLTRB(14, _bar + 8, 14, 12),
                      itemCount: chat.messages.length + (chat.waiting ? 1 : 0),
                      itemBuilder: (context, i) => i == chat.messages.length
                          ? _Bubble(
                              key: const Key('bubble-waiting'),
                              message: const ChatMessage(
                                fromUser: false,
                                text: 'Thinking',
                                failed: true,
                              ),
                              maxWidth: box.maxWidth * 0.78,
                              gap: 12,
                            )
                          : _Bubble(
                              key: Key('bubble-$i'),
                              message: chat.messages[i],
                              maxWidth: box.maxWidth * 0.78,
                              gap:
                                  i > 0 &&
                                      chat.messages[i - 1].fromUser !=
                                          chat.messages[i].fromUser
                                  ? 12
                                  : 4,
                            ),
                    ),
                  ),
                ),
              // A strip behind the header so messages scroll under it cleanly.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: _bar,
                child: IgnorePointer(
                  child: ColoredBox(
                    color: RemyColors.screen.withValues(alpha: t),
                  ),
                ),
              ),
              if (t < 1)
                Positioned(
                  left: 16,
                  right: 16,
                  top: 48 + _big + 16,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      excluding: !chat.isEmpty,
                      child: Opacity(
                        opacity: 1 - t,
                        child: Text(
                          greeting,
                          textAlign: TextAlign.center,
                          style: RemyText.greeting,
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: left,
                top: top,
                child: Pressable(
                  key: const Key('remy-header'),
                  label: 'Remy, profile',
                  radius: BorderRadius.circular(size / 2),
                  onTap: onProfile,
                  builder: (context, pressed) => Opacity(
                    opacity: pressed ? 0.6 : 1,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        RemyAvatar(size: size),
                        if (t > 0)
                          ClipRect(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              widthFactor: t,
                              child: Opacity(
                                opacity: t,
                                child: const Padding(
                                  padding: EdgeInsets.only(left: 9, right: 4),
                                  child: Text('Remy', style: RemyText.title),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 6,
                top: 6,
                child: RemyIconButton(
                  key: const Key('chats-button'),
                  icon: RemyIcons.menu,
                  label: 'Chats',
                  onTap: onChats,
                ),
              ),
              Positioned(
                right: 6,
                top: 6,
                child: RemyIconButton(
                  key: const Key('new-chat-button'),
                  icon: RemyIcons.compose,
                  label: 'New chat',
                  onTap: onNew,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    super.key,
    required this.message,
    required this.maxWidth,
    required this.gap,
  });

  final ChatMessage message;
  final double maxWidth;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final mine = message.fromUser;
    const round = Radius.circular(20);
    const tail = Radius.circular(6);
    return Padding(
      padding: EdgeInsets.only(top: gap),
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Semantics(
            label: '${mine ? 'You' : 'Remy'}: ${message.text}',
            excludeSemantics: true,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: mine ? RemyColors.bubbleUser : RemyColors.bubbleRemy,
                borderRadius: BorderRadius.only(
                  topLeft: round,
                  topRight: round,
                  bottomLeft: mine ? round : tail,
                  bottomRight: mine ? tail : round,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: Text(
                  message.text,
                  style: RemyText.body.copyWith(
                    color: mine
                        ? RemyColors.onBubbleUser
                        : (message.failed ? RemyColors.text2 : RemyColors.text),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
