import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// A real button without Material's ripple: it counts on release, cancels when
/// the finger slides away, works from a keyboard and shows a focus ring.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    required this.builder,
    this.label,
    this.selected,
    this.radius = const BorderRadius.all(Radius.circular(10)),
  });

  final VoidCallback? onTap;
  final Widget Function(BuildContext context, bool pressed) builder;

  /// Read out in place of the visible content when set.
  final String? label;
  final bool? selected;
  final BorderRadius radius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;
  bool _focused = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      selected: widget.selected,
      label: widget.label,
      excludeSemantics: widget.label != null,
      onTap: widget.onTap,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: enabled ? (_) => _setPressed(true) : null,
          onTapUp: enabled ? (_) => _setPressed(false) : null,
          onTapCancel: enabled ? () => _setPressed(false) : null,
          onTap: widget.onTap,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: _focused
                ? BoxDecoration(
                    border: Border.all(color: RemyColors.brand, width: 2),
                    borderRadius: widget.radius,
                  )
                : const BoxDecoration(),
            child: widget.builder(context, _pressed),
          ),
        ),
      ),
    );
  }
}
