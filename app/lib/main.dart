import 'package:flutter/material.dart';

import 'core/engine.dart';
import 'core/key_vault.dart';
import 'core/replies.dart';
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
      home: ChatScreen(replies: replies, vault: vault),
    );
  }
}
