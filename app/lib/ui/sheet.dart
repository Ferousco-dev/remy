import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import 'choices.dart';
import 'icons.dart';
import 'pressable.dart';
import 'tokens.dart';

typedef SheetPageBuilder =
    Widget Function(BuildContext context, RemySheetState sheet);

/// A bottom sheet with two pages. It slides up, drags down to close, and the
/// second page slides in from the right. Every sheet in the app uses this.
class RemySheet extends StatefulWidget {
  const RemySheet({
    super.key,
    required this.open,
    required this.onClose,
    required this.firstLabel,
    required this.secondLabel,
    required this.first,
    required this.second,
    this.height = 445,
    this.secondHeight,
    this.onPage,
    this.sheetKey = const Key('sheet'),
    this.scrimKey = const Key('scrim'),
  });

  final bool open;
  final VoidCallback onClose;
  final String firstLabel;
  final String secondLabel;
  final SheetPageBuilder first;
  final SheetPageBuilder second;
  final double height;

  /// Height while the second page shows. Same as [height] when left out.
  final double? secondHeight;

  /// Called when the page changes by a tap. Not called when the sheet reopens,
  /// which always starts on the first page.
  final ValueChanged<bool>? onPage;
  final Key sheetKey;
  final Key scrimKey;

  @override
  State<RemySheet> createState() => RemySheetState();
}

class RemySheetState extends State<RemySheet> with TickerProviderStateMixin {
  static const double _inset = 7;

  /// Px the sheet is pushed down: 0 is open, [_closed] is gone.
  late final AnimationController _offset;
  late final AnimationController _page;
  late final Animation<double> _pageCurve;

  bool _onSecond = false;
  bool _reduce = false;
  double _dragRaw = 0;

  bool get onSecond => _onSecond;

  double get _tallest =>
      math.max(widget.height, widget.secondHeight ?? widget.height);

  /// How far down the sheet sits when it is fully away.
  double get _closed => _tallest + 48;

  double get _heightNow {
    final second = widget.secondHeight ?? widget.height;
    if (_reduce) return _onSecond ? second : widget.height;
    return lerpDouble(widget.height, second, _pageCurve.value)!;
  }

  @override
  void initState() {
    super.initState();
    _offset = AnimationController.unbounded(
      vsync: this,
      value: widget.open ? 0 : _closed,
    );
    _page = AnimationController(vsync: this);
    _pageCurve = CurvedAnimation(
      parent: _page,
      curve: RemyMotion.page,
      reverseCurve: RemyMotion.page.flipped,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(RemySheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.open == widget.open) return;
    if (widget.open) {
      // The sheet always opens on its first page.
      _page.value = 0;
      _onSecond = false;
      _settle();
    } else {
      _offset.animateTo(
        _closed,
        duration: _reduce ? RemyMotion.reduced : RemyMotion.sheetOut,
        curve: _reduce ? Curves.linear : RemyMotion.easeIn,
      );
    }
  }

  @override
  void dispose() {
    _offset.dispose();
    _page.dispose();
    super.dispose();
  }

  void _settle() {
    _offset.animateTo(
      0,
      duration: _reduce ? RemyMotion.reduced : RemyMotion.sheetIn,
      curve: _reduce ? Curves.linear : RemyMotion.spring,
    );
  }

  void showPage({required bool second}) {
    widget.onPage?.call(second);
    setState(() => _onSecond = second);
    final duration = _reduce ? RemyMotion.reduced : RemyMotion.pageSlide;
    if (second) {
      _page.animateTo(1, duration: duration);
    } else {
      _page.animateBack(0, duration: duration);
    }
  }

  void dragStart(DragStartDetails details) {
    if (!widget.open) return;
    _offset.stop();
    _dragRaw = _offset.value;
  }

  void dragUpdate(DragUpdateDetails details) {
    if (!widget.open) return;
    _dragRaw += details.delta.dy;
    // Follows the finger down, resists going up.
    _offset.value = _dragRaw < 0 ? _dragRaw * 0.3 : _dragRaw;
  }

  void dragEnd(DragEndDetails details) {
    if (!widget.open) return;
    final release = decideSheetRelease(
      dragged: _offset.value,
      velocity: details.primaryVelocity ?? 0,
      height: _heightNow,
    );
    if (release == SheetRelease.dismiss) {
      widget.onClose();
    } else {
      _settle();
    }
  }

  void dragCancel() {
    if (widget.open) _settle();
  }

  void _back() {
    if (_onSecond) {
      showPage(second: false);
    } else {
      widget.onClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final room = media.size.height - media.padding.top - _inset * 2;

    final sheet = Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: _onSecond ? widget.secondLabel : widget.firstLabel,
      child: AnimatedBuilder(
        animation: _pageCurve,
        builder: (context, child) => Container(
          key: widget.sheetKey,
          height: math.min(_heightNow, room),
          clipBehavior: Clip.antiAlias,
          decoration: const BoxDecoration(
            color: RemyColors.sheet,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(34),
              bottom: Radius.circular(44),
            ),
            boxShadow: [
              BoxShadow(
                color: RemyColors.shadowSheet,
                blurRadius: 24,
                offset: Offset(0, -2),
              ),
            ],
          ),
          child: child,
        ),
        child: Stack(
          children: [
            Positioned.fill(child: _pages()),
            const Positioned(
              top: 5,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: SizedBox(
                    width: 32,
                    height: 4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: RemyColors.grabber,
                        borderRadius: BorderRadius.all(Radius.circular(2)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return PopScope(
      canPop: !widget.open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AnimatedBuilder(
        animation: _offset,
        child: sheet,
        builder: (context, child) {
          final offset = _offset.value;
          if (!widget.open && offset >= _closed - 0.5) {
            return const SizedBox.shrink();
          }
          final shown = (1 - offset / _closed).clamp(0.0, 1.0);
          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  key: widget.scrimKey,
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTap: widget.onClose,
                  child: ColoredBox(
                    color: RemyColors.scrim.withValues(
                      alpha: RemyColors.scrimOpacity * shown,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: _inset,
                right: _inset,
                bottom: _inset,
                // With reduced motion the sheet fades in place and does not slide.
                child: _reduce
                    ? Opacity(opacity: shown, child: child)
                    : Transform.translate(
                        offset: Offset(0, offset),
                        child: child,
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _pages() {
    final first = widget.first(context, this);
    final second = widget.second(context, this);
    return LayoutBuilder(
      builder: (context, box) => AnimatedBuilder(
        animation: _pageCurve,
        builder: (context, _) {
          final p = _pageCurve.value;
          final width = box.maxWidth;
          Widget back = Stack(
            children: [
              first,
              Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(
                    color: RemyColors.scrim.withValues(
                      alpha: _reduce ? 0 : 0.08 * p,
                    ),
                  ),
                ),
              ),
            ],
          );
          Widget front = ColoredBox(color: RemyColors.sheet, child: second);
          if (_reduce) {
            back = Opacity(opacity: 1 - p, child: back);
            front = Opacity(opacity: p, child: front);
          } else {
            back = Transform.translate(
              offset: Offset(-0.3 * width * p, 0),
              child: back,
            );
            front = Transform.translate(
              offset: Offset(width * (1 - p), 0),
              child: front,
            );
          }
          return Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: _onSecond,
                  child: ExcludeSemantics(excluding: _onSecond, child: back),
                ),
              ),
              if (p > 0)
                Positioned.fill(
                  child: IgnorePointer(
                    ignoring: !_onSecond,
                    child: ExcludeSemantics(
                      excluding: !_onSecond,
                      child: front,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// One page of a sheet: a header that drags the sheet, and scrolling content.
class SheetPage extends StatelessWidget {
  const SheetPage({
    super.key,
    required this.title,
    required this.headerKey,
    required this.leadingKey,
    required this.leadingIcon,
    required this.leadingLabel,
    required this.onLeading,
    required this.sheet,
    required this.children,
  });

  final String title;
  final Key headerKey;
  final Key leadingKey;
  final RemyIconData leadingIcon;
  final String leadingLabel;
  final VoidCallback onLeading;
  final RemySheetState sheet;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 79),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // The whole header is the handle for dragging the sheet down.
              Positioned.fill(
                child: GestureDetector(
                  key: headerKey,
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onVerticalDragStart: sheet.dragStart,
                  onVerticalDragUpdate: sheet.dragUpdate,
                  onVerticalDragEnd: sheet.dragEnd,
                  onVerticalDragCancel: sheet.dragCancel,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(64, 27.5, 64, 27.5),
                child: IgnorePointer(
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
              ),
              Positioned(
                left: 15,
                top: 15.5,
                child: Pressable(
                  key: leadingKey,
                  label: leadingLabel,
                  radius: BorderRadius.circular(22),
                  onTap: onLeading,
                  builder: (context, pressed) => Padding(
                    padding: const EdgeInsets.all(3),
                    child: AnimatedScale(
                      scale: pressed ? 0.94 : 1,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 120),
                      child: Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: RemyColors.headerButton,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: RemyColors.shadowButton,
                              blurRadius: 16,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: RemyIcon(
                          leadingIcon,
                          size: 18,
                          color: RemyColors.title,
                          stroke: 1.8,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}

/// A rounded card of rows with a thin line between them.
class SheetGroup extends StatelessWidget {
  const SheetGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: RemyColors.group,
        borderRadius: BorderRadius.all(Radius.circular(20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++)
            Stack(
              children: [
                children[i],
                if (i < children.length - 1)
                  const Positioned(
                    left: 16,
                    right: 16,
                    bottom: 0,
                    height: 1,
                    child: IgnorePointer(
                      child: ColoredBox(color: RemyColors.hairline),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class SheetRowBox extends StatelessWidget {
  const SheetRowBox({
    super.key,
    required this.children,
    this.minHeight = 44,
    this.vertical = 0,
  });

  final List<Widget> children;
  final double minHeight;
  final double vertical;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: vertical),
        child: Row(children: children),
      ),
    );
  }
}

/// A row's main text. It dims at once when pressed and eases back on release.
class SheetRowLabel extends StatelessWidget {
  const SheetRowLabel(
    this.text, {
    super.key,
    required this.pressed,
    this.color,
    this.colorDuration = Duration.zero,
  });

  final String text;
  final bool pressed;
  final Color? color;
  final Duration colorDuration;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: pressed ? 0.45 : 1,
      duration: pressed ? Duration.zero : RemyMotion.labelRelease,
      curve: Curves.easeOut,
      child: AnimatedDefaultTextStyle(
        style: RemyText.body.copyWith(color: color),
        duration: colorDuration,
        child: Text(text),
      ),
    );
  }
}
