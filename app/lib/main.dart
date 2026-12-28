import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'core/core_replies.dart';
import 'core/engine.dart';
import 'core/key_vault.dart';
import 'core/replies.dart';
import 'core/remy_core.dart';
import 'ui/chat_screen.dart';
import 'ui/tokens.dart';

void main() => runApp(RemyApp(replies: createReplies(), vault: createVault()));

class RemyApp extends StatelessWidget {
  const RemyApp({super.key, this.replies, this.vault});

  /// The real reply source and key store. Tests leave them out.
  final ReplySource? replies;
  final KeyVault? vault;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Remy',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: RemyText.family,
        scaffoldBackgroundColor: RemyColors.screen,
        splashFactory: NoSplash.splashFactory,
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: RemyColors.brand,
          selectionColor: RemyColors.brand.withValues(alpha: 0.22),
          selectionHandleColor: RemyColors.brand,
        ),
      ),
      home: const _PersistenceInitializer(child: ChatScreen(replies: replies, vault: vault)),
    );
  }
}

/// Initializes the database path on the Go core before the first chat call.
class _PersistenceInitializer extends StatefulWidget {
  const _PersistenceInitializer({required this.child});

  final Widget child;

  @override
  State<_PersistenceInitializer> createState() => _PersistenceInitializerState();
}

class _PersistenceInitializerState extends State<_PersistenceInitializer> {
  @override
  void initState() {
    super.initState();
    _initDbPath();
  }

  Future<void> _initDbPath() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final path = '${dir.path}/remy.db';
      final core = RemyCore.open();
      setDbPath(core, path);
    } catch (_) {
      // Database path could not be set; persistence will fall back to memory.
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}