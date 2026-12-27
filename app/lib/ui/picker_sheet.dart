import 'package:flutter/widgets.dart';

import 'brand_mark.dart';

import 'choices.dart';
import 'icons.dart';
import 'overdrive_banner.dart';
import 'pressable.dart';
import 'sheet.dart';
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
    required this.connected,
    required this.onSetup,
  });

  final bool open;
  final VoidCallback onClose;
  final String modelId;
  final Effort effort;
  final ValueChanged<String> onModel;
  final ValueChanged<Effort> onEffort;

  /// Ids of the cloud models whose key has been added.
  final Set<String> connected;

  /// Called when a cloud model with no key is tapped.
  final ValueChanged<String> onSetup;

  @override
  State<PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<PickerSheet> {
  bool _onEffort = false;

  void _tapModel(ModelChoice model) {
    if (model.needsKey && !widget.connected.contains(model.id)) {
      // Keys are added in Settings, never in this sheet.
      widget.onSetup(model.id);
      return;
    }
    widget.onModel(model.id);
  }

  /// True when the Overdrive banner should appear already playing. It only
  /// animates in when Overdrive is picked while the effort page is showing.
  bool _bannerSettled = true;

  @override
  void didUpdateWidget(PickerSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The sheet always reopens on the model page.
    if (!oldWidget.open && widget.open) _onEffort = false;
  }

  @override
  Widget build(BuildContext context) {
    return RemySheet(
      open: widget.open,
      onClose: widget.onClose,
      firstLabel: 'Select model',
      secondLabel: 'Effort',
      onPage: (effort) => setState(() {
        _onEffort = effort;
        if (effort) _bannerSettled = true;
      }),
      first: _models,
      second: _effort,
    );
  }

  Widget _models(BuildContext context, RemySheetState sheet) {
    return SheetPage(
      title: 'Select model',
      headerKey: const Key('models-header'),
      leadingKey: const Key('close-button'),
      leadingIcon: RemyIcons.cancel,
      leadingLabel: 'Close',
      onLeading: widget.onClose,
      sheet: sheet,
      children: [
        SheetGroup(
          children: [
            for (final model in modelChoices)
              _ModelRow(
                key: Key('model-${model.id}'),
                model: model,
                selected: model.id == widget.modelId,
                connected: widget.connected.contains(model.id),
                onTap: () => _tapModel(model),
              ),
          ],
        ),
        const SizedBox(height: 12),
        SheetGroup(
          children: [
            Pressable(
              key: const Key('effort-row'),
              label: 'Effort, ${widget.effort.label}',
              radius: BorderRadius.circular(20),
              onTap: () => sheet.showPage(second: true),
              builder: (context, pressed) => SheetRowBox(
                children: [
                  Expanded(child: SheetRowLabel('Effort', pressed: pressed)),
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
  }

  Widget _effort(BuildContext context, RemySheetState sheet) {
    return SheetPage(
      title: 'Effort',
      headerKey: const Key('effort-header'),
      leadingKey: const Key('back-button'),
      leadingIcon: RemyIcons.arrowLeft,
      leadingLabel: 'Back',
      onLeading: () => sheet.showPage(second: false),
      sheet: sheet,
      children: [
        SheetGroup(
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
                reduceMotion: MediaQuery.disableAnimationsOf(context),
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
        final row = SheetRowBox(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: SheetRowLabel(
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
    required this.connected,
    required this.onTap,
  });

  final ModelChoice model;
  final bool selected;
  final bool connected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final locked = model.needsKey && !connected;
    return Pressable(
      key: Key('model-row-${model.id}'),
      selected: selected,
      radius: BorderRadius.circular(20),
      onTap: onTap,
      builder: (context, pressed) => SheetRowBox(
        minHeight: 61,
        vertical: 10,
        children: [
          if (model.needsKey) ...[
            BrandMark(id: model.id, name: model.name),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SheetRowLabel(model.name, pressed: pressed),
                const SizedBox(height: 2),
                Text(
                  model.needsKey && connected ? 'Connected' : model.blurb,
                  style: RemyText.blurb,
                ),
              ],
            ),
          ),
          if (selected)
            const RemyIcon(
              RemyIcons.tick,
              size: 18,
              color: RemyColors.check,
              stroke: 1.8,
            )
          else if (locked)
            Text(
              'Set up',
              style: RemyText.small.copyWith(color: RemyColors.text2),
            ),
        ],
      ),
    );
  }
}
