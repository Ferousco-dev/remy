import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'choices.dart';
import 'icons.dart';
import 'overdrive_banner.dart';
import 'pressable.dart';
import 'tokens.dart';

/// The bottom sheet with two pages: pick a model, then pick an effort level.
class PickerSheet extends StatefulWidget {
  const PickerSheet({
    super.key,
    required this.open,
    required this.onClose,
    required this.modelId,
    required this.effort,
    required this.onModel,
    required this.onEffort,
  });

  final bool open;
  final VoidCallback onClose;
  final String modelId;
  final Effort effort;
  final ValueChanged<String> onModel;
  final ValueChanged<Effort> onEffort;

  @override
  State<PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<PickerSheet>
    with TickerProviderStateMixin {
  static const double _height = 445;
  static const double _inset = 7;

  /// How far down the sheet sits when it is fully away.
  static const double _closed = _height + 48;

  /// Px the sheet is pushed down: 0 is open, [_closed] is gone.
  late final AnimationController _offset;
  late final AnimationController _page;
  late final Animation<double> _pageCurve;

  bool _onEffort = false;
  bool _reduce = false;
  double _dragRaw = 0;

  /// True when the Overdrive banner should appear already playing. It only
  /// animates in when Overdrive is picked while the effort page is showing.
  bool _bannerSettled = true;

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
  void didUpdateWidget(PickerSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.open == widget.open) return;
    if (widget.open) {
      // The sheet always opens on the model page.
      _page.value = 0;
      _onEffort = false;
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

  void _showPage({required bool effort}) {
    setState(() {
      _onEffort = effort;
      if (effort) _bannerSettled = true;
    });
    final duration = _reduce ? RemyMotion.reduced : RemyMotion.pageSlide;
    if (effort) {
      _page.animateTo(1, duration: duration);
    } else {
      _page.animateBack(0, duration: duration);
    }
  }

  void _dragStart(DragStartDetails details) {
    if (!widget.open) return;
    _offset.stop();
    _dragRaw = _offset.value;
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (!widget.open) return;
    _dragRaw += details.delta.dy;
    // Follows the finger down, resists going up.
    _offset.value = _dragRaw < 0 ? _dragRaw * 0.3 : _dragRaw;
  }

  void _dragEnd(DragEndDetails details) {
    if (!widget.open) return;
    final release = decideSheetRelease(
      dragged: _offset.value,
      velocity: details.primaryVelocity ?? 0,
      height: _height,
    );
    if (release == SheetRelease.dismiss) {
      widget.onClose();
    } else {
      _settle();
    }
  }

  void _dragCancel() {
    if (widget.open) _settle();
  }

  void _back() {
    if (_onEffort) {
      _showPage(effort: false);
    } else {
      widget.onClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height = math.min(
      _height,
      media.size.height - media.padding.top - _inset * 2,
    );

    final sheet = Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: _onEffort ? 'Effort' : 'Select model',
      child: Container(
        key: const Key('sheet'),
        height: height,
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
                  key: const Key('scrim'),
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
    final models = _SheetPage(
      title: 'Select model',
      headerKey: const Key('models-header'),
      leadingKey: const Key('close-button'),
      leadingIcon: RemyIcons.cancel,
      leadingLabel: 'Close',
      onLeading: widget.onClose,
      onDragStart: _dragStart,
      onDragUpdate: _dragUpdate,
      onDragEnd: _dragEnd,
      onDragCancel: _dragCancel,
      children: [
        _Group(
          children: [
            for (final model in modelChoices)
              _ModelRow(
                key: Key('model-${model.id}'),
                model: model,
                selected: model.id == widget.modelId,
                onTap: () => widget.onModel(model.id),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _Group(
          children: [
            Pressable(
              key: const Key('effort-row'),
              label: 'Effort, ${widget.effort.label}',
              radius: BorderRadius.circular(20),
              onTap: () => _showPage(effort: true),
              builder: (context, pressed) => _RowBox(
                children: [
                  Expanded(child: _RowLabel('Effort', pressed: pressed)),
                  Text(
                    widget.effort.label,
                    style: RemyText.body.copyWith(color: RemyColors.text2),
                  ),
                  const SizedBox(width: 4),
                  const RemyIcon(
                    RemyIcons.arrowRight,
                    size: 14,
                    color: RemyColors.text2,
                    stroke: 1.05,
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );

    final effort = _SheetPage(
      title: 'Effort',
      headerKey: const Key('effort-header'),
      leadingKey: const Key('back-button'),
      leadingIcon: RemyIcons.arrowLeft,
      leadingLabel: 'Back',
      onLeading: () => _showPage(effort: false),
      onDragStart: _dragStart,
      onDragUpdate: _dragUpdate,
      onDragEnd: _dragEnd,
      onDragCancel: _dragCancel,
      children: [
        _Group(
          children: [
            for (final level in Effort.values)
              _EffortRow(
                key: Key('effort-${level.name}'),
                level: level,
                selected: level == widget.effort,
                bannerActive:
                    widget.effort == Effort.overdrive &&
                    widget.open &&
                    _onEffort,
                bannerSettled: _bannerSettled,
                reduceMotion: _reduce,
                onTap: () {
                  if (level == Effort.overdrive &&
                      widget.effort != Effort.overdrive) {
                    _bannerSettled = false;
                  }
                  widget.onEffort(level);
                },
              ),
          ],
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Text(
            'More effort means deeper answers, and they take longer.',
            style: RemyText.footnote,
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, box) => AnimatedBuilder(
        animation: _pageCurve,
        builder: (context, _) {
          final p = _pageCurve.value;
          final width = box.maxWidth;
          Widget back = Stack(
            children: [
              models,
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
          Widget front = ColoredBox(color: RemyColors.sheet, child: effort);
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
                  ignoring: _onEffort,
                  child: ExcludeSemantics(excluding: _onEffort, child: back),
                ),
              ),
              if (p > 0)
                Positioned.fill(
                  child: IgnorePointer(
                    ignoring: !_onEffort,
                    child: ExcludeSemantics(
                      excluding: !_onEffort,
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

class _SheetPage extends StatelessWidget {
  const _SheetPage({
    required this.title,
    required this.headerKey,
    required this.leadingKey,
    required this.leadingIcon,
    required this.leadingLabel,
    required this.onLeading,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onDragCancel,
    required this.children,
  });

  final String title;
  final Key headerKey;
  final Key leadingKey;
  final RemyIconData leadingIcon;
  final String leadingLabel;
  final VoidCallback onLeading;
  final GestureDragStartCallback onDragStart;
  final GestureDragUpdateCallback onDragUpdate;
  final GestureDragEndCallback onDragEnd;
  final VoidCallback onDragCancel;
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
                  onVerticalDragStart: onDragStart,
                  onVerticalDragUpdate: onDragUpdate,
                  onVerticalDragEnd: onDragEnd,
                  onVerticalDragCancel: onDragCancel,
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
class _Group extends StatelessWidget {
  const _Group({required this.children});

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

class _RowBox extends StatelessWidget {
  const _RowBox({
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
class _RowLabel extends StatelessWidget {
  const _RowLabel(
    this.text, {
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

class _EffortRow extends StatelessWidget {
  const _EffortRow({
    super.key,
    required this.level,
    required this.selected,
    required this.bannerActive,
    required this.bannerSettled,
    required this.reduceMotion,
    required this.onTap,
  });

  final Effort level;
  final bool selected;
  final bool bannerActive;
  final bool bannerSettled;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final special = level == Effort.overdrive;
    final onBanner = special && bannerActive;
    return Pressable(
      selected: selected,
      radius: BorderRadius.circular(20),
      onTap: onTap,
      builder: (context, pressed) {
        final row = _RowBox(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: _RowLabel(
                      level.label,
                      pressed: pressed,
                      color: onBanner ? RemyColors.bannerText : null,
                      colorDuration:
                          !special ||
                              reduceMotion ||
                              (onBanner && bannerSettled)
                          ? Duration.zero
                          : (onBanner
                                ? RemyMotion.bannerLabelIn
                                : RemyMotion.bannerLabelOut),
                    ),
                  ),
                  if (level == Effort.standard) const _Chip('Default'),
                ],
              ),
            ),
            // On the Overdrive row the mascot takes the tick's place.
            if (selected && !special)
              const RemyIcon(
                RemyIcons.tick,
                size: 18,
                color: RemyColors.check,
                stroke: 1.8,
              ),
          ],
        );
        if (!special) return row;
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(20),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: OverdriveBanner(
                  key: const Key('overdrive-banner'),
                  active: bannerActive,
                  instant: bannerSettled,
                ),
              ),
              row,
            ],
          ),
        );
      },
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 4.5),
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 3),
      decoration: const BoxDecoration(
        color: RemyColors.chip,
        borderRadius: BorderRadius.all(Radius.circular(999)),
      ),
      child: Text(text, style: RemyText.chip),
    );
  }
}

class _ModelRow extends StatelessWidget {
  const _ModelRow({
    super.key,
    required this.model,
    required this.selected,
    required this.onTap,
  });

  final ModelChoice model;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      selected: selected,
      radius: BorderRadius.circular(20),
      onTap: onTap,
      builder: (context, pressed) => _RowBox(
        minHeight: 61,
        vertical: 10,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _RowLabel(model.name, pressed: pressed),
                const SizedBox(height: 2),
                Text(model.blurb, style: RemyText.blurb),
              ],
            ),
          ),
          if (selected)
            const RemyIcon(
              RemyIcons.tick,
              size: 18,
              color: RemyColors.check,
              stroke: 1.8,
            ),
        ],
      ),
    );
  }
}
