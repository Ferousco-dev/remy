import 'package:flutter/widgets.dart';

import 'choices.dart';
import 'icons.dart';
import 'pressable.dart';
import 'sheet.dart';
import 'tokens.dart';

/// The sheet behind the + button: add a photo or file, and manage connectors.
class AttachSheet extends StatelessWidget {
  const AttachSheet({
    super.key,
    required this.open,
    required this.onClose,
    required this.connectorsOn,
    required this.onConnector,
  });

  final bool open;
  final VoidCallback onClose;
  final Set<String> connectorsOn;

  /// Called with a connector's id and whether it should now be on.
  final void Function(String id, bool on) onConnector;

  @override
  Widget build(BuildContext context) {
    // Larger text needs a taller first page, so nothing hides below the fold.
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
    return RemySheet(
      open: open,
      onClose: onClose,
      height: 236 + 64 * (scale - 1).clamp(0.0, 2.0),
      secondHeight: 445,
      firstLabel: 'Add to chat',
      secondLabel: 'Connectors',
      sheetKey: const Key('attach-sheet'),
      scrimKey: const Key('attach-scrim'),
      first: _add,
      second: _connectors,
    );
  }

  Widget _add(BuildContext context, RemySheetState sheet) {
    final count = connectorsOn.length;
    return SheetPage(
      title: 'Add to chat',
      headerKey: const Key('attach-header'),
      leadingKey: const Key('attach-close'),
      leadingIcon: RemyIcons.cancel,
      leadingLabel: 'Close',
      onLeading: onClose,
      sheet: sheet,
      children: [
        // Camera, photos and files are drawn but not wired up yet.
        const Row(
          children: [
            Expanded(
              child: _Tile(
                key: Key('attach-camera'),
                icon: RemyIcons.camera,
                label: 'Camera',
              ),
            ),
            SizedBox(width: 8),
            Expanded(
              child: _Tile(
                key: Key('attach-photos'),
                icon: RemyIcons.image,
                label: 'Photos',
              ),
            ),
            SizedBox(width: 8),
            Expanded(
              child: _Tile(
                key: Key('attach-files'),
                icon: RemyIcons.file,
                label: 'Files',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SheetGroup(
          children: [
            Pressable(
              key: const Key('connectors-row'),
              label: 'Connectors, $count on',
              radius: BorderRadius.circular(20),
              onTap: () => sheet.showPage(second: true),
              builder: (context, pressed) => SheetRowBox(
                children: [
                  Expanded(
                    child: SheetRowLabel('Connectors', pressed: pressed),
                  ),
                  Text(
                    '$count on',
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

  Widget _connectors(BuildContext context, RemySheetState sheet) {
    return SheetPage(
      title: 'Connectors',
      headerKey: const Key('connectors-header'),
      leadingKey: const Key('connectors-back'),
      leadingIcon: RemyIcons.arrowLeft,
      leadingLabel: 'Back',
      onLeading: () => sheet.showPage(second: false),
      sheet: sheet,
      children: [
        SheetGroup(
          children: [
            for (final connector in connectorChoices)
              _ConnectorRow(
                key: Key('connector-${connector.id}'),
                connector: connector,
                on: connectorsOn.contains(connector.id),
                onTap: () => onConnector(
                  connector.id,
                  !connectorsOn.contains(connector.id),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        SheetGroup(
          children: [
            // Drawn but not wired up yet.
            Pressable(
              key: const Key('connector-add'),
              radius: BorderRadius.circular(20),
              onTap: () {},
              builder: (context, pressed) => SheetRowBox(
                children: [
                  const RemyIcon(
                    RemyIcons.add,
                    size: 16,
                    color: RemyColors.icon,
                    stroke: 1.2,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SheetRowLabel('Add a connector', pressed: pressed),
                  ),
                ],
              ),
            ),
          ],
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Text(
            'Remy asks before a connector changes anything.',
            style: RemyText.footnote,
          ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.icon, required this.label});

  final RemyIconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      radius: BorderRadius.circular(18),
      onTap: () {},
      builder: (context, pressed) => Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(
          color: pressed ? RemyColors.pressed : RemyColors.group,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RemyIcon(icon, size: 22, color: RemyColors.icon, stroke: 1.5),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: RemyText.small,
            ),
          ],
        ),
      ),
    );
  }
}

class _ConnectorRow extends StatelessWidget {
  const _ConnectorRow({
    super.key,
    required this.connector,
    required this.on,
    required this.onTap,
  });

  final ConnectorChoice connector;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      label: '${connector.name}, ${on ? 'on' : 'off'}',
      radius: BorderRadius.circular(20),
      onTap: onTap,
      builder: (context, pressed) => SheetRowBox(
        minHeight: 52,
        vertical: 8,
        children: [
          ConnectorMark(name: connector.name),
          const SizedBox(width: 12),
          Expanded(child: SheetRowLabel(connector.name, pressed: pressed)),
          const SizedBox(width: 8),
          RemySwitch(on: on),
        ],
      ),
    );
  }
}

/// A connector's badge: its first letter on a plain tile. The one place to
/// swap in real logos later.
class ConnectorMark extends StatelessWidget {
  const ConnectorMark({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: RemyColors.mark,
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
      child: ExcludeSemantics(
        child: Text(
          name.substring(0, 1).toUpperCase(),
          textScaler: TextScaler.noScaling,
          style: RemyText.mark,
        ),
      ),
    );
  }
}

/// The picture of a switch. The row around it is the button.
class RemySwitch extends StatelessWidget {
  const RemySwitch({super.key, required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : RemyMotion.switchFlip;
    return AnimatedContainer(
      duration: duration,
      curve: Curves.easeOut,
      width: 44,
      height: 26,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: on ? RemyColors.check : RemyColors.switchOff,
        borderRadius: const BorderRadius.all(Radius.circular(13)),
      ),
      child: AnimatedAlign(
        duration: duration,
        curve: Curves.easeOut,
        alignment: on ? Alignment.centerRight : Alignment.centerLeft,
        child: const SizedBox(
          width: 22,
          height: 22,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: RemyColors.switchKnob,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: RemyColors.shadowButton,
                  blurRadius: 3,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
