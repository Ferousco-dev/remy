import 'package:flutter/material.dart';

import 'ui/chat_screen.dart';
import 'ui/tokens.dart';

void main() => runApp(const RemyApp());

class RemyApp extends StatelessWidget {
  const RemyApp({super.key});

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
      home: const ChatScreen(),
    );
  }
}
