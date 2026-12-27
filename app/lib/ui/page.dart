import 'package:flutter/material.dart' show Material;
import 'package:flutter/widgets.dart';

import 'icons.dart';
import 'pressable.dart';
import 'tokens.dart';

/// A full page that slides in from the right, or fades when motion is off.
Route<T> remyRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    pageBuilder: (context, animation, secondary) => page,
    transitionDuration: RemyMotion.pageSlide,
    reverseTransitionDuration: RemyMotion.sheetOut,
    transitionsBuilder: (context, animation, secondary, child) {
      if (MediaQuery.disableAnimationsOf(context)) {
        return FadeTransition(opacity: animation, child: child);
      }
      return SlideTransition(
        position: Tween(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: RemyMotion.page)),
        child: child,
      );
    },
  );
}

/// A round icon button. With [raised] it sits on a soft white disc.
class RemyIconButton extends StatelessWidget {
  const RemyIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.raised = false,
  });

  final RemyIconData icon;
  final String label;
  final VoidCallback onTap;
  final bool raised;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      label: label,
      radius: BorderRadius.circular(22),
      onTap: onTap,
      builder: (context, pressed) => Padding(
        padding: const EdgeInsets.all(3),
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: raised
                ? RemyColors.headerButton
                : (pressed ? RemyColors.pressed : null),
            shape: BoxShape.circle,
            boxShadow: raised
                ? const [
                    BoxShadow(
                      color: RemyColors.shadowButton,
                      blurRadius: 16,
                      offset: Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Opacity(
            opacity: pressed ? 0.5 : 1,
            child: RemyIcon(
              icon,
              size: raised ? 18 : 20,
              color: RemyColors.title,
              stroke: raised ? 1.8 : 1.5,
            ),
          ),
        ),
      ),
    );
  }
}

/// A page with a back button, a title and scrolling content.
class RemyPage extends StatelessWidget {
  const RemyPage({
    super.key,
    required this.title,
    required this.children,
    this.trailing,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    // A pushed page has no text style above it, so it sets its own.
    return DefaultTextStyle(
      style: RemyText.body,
      child: Material(
        color: RemyColors.sheet,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 60,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 64),
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: RemyText.title,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      child: RemyIconButton(
                        key: const Key('page-back'),
                        icon: RemyIcons.arrowLeft,
                        label: 'Back',
                        raised: true,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                    if (trailing != null)
                      Positioned(right: 12, child: trailing!),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    18,
                    4,
                    18,
                    24 + MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  children: children,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small heading above a group of rows.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Semantics(
        header: true,
        child: Text(text, style: RemyText.section),
      ),
    );
  }
}

/// A small filled button with a word on it. Dim and dead when [onTap] is null.
class RemyTextButton extends StatelessWidget {
  const RemyTextButton({
    super.key,
    required this.text,
    required this.label,
    required this.onTap,
  });

  final String text;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      label: label,
      radius: BorderRadius.circular(16),
      onTap: onTap,
      builder: (context, pressed) => Opacity(
        opacity: onTap == null ? 0.4 : (pressed ? 0.75 : 1),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: const BoxDecoration(
            color: RemyColors.brand,
            borderRadius: BorderRadius.all(Radius.circular(16)),
          ),
          child: Text(
            text,
            style: RemyText.small.copyWith(
              color: RemyColors.onBrand,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
