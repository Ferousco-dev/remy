import 'package:flutter/widgets.dart';

import 'chat_screen.dart';
import 'icons.dart';
import 'page.dart';
import 'pressable.dart';
import 'sheet.dart';
import 'tokens.dart';

/// Who Remy is and how it is set up right now.
class ProfilePage extends StatelessWidget {
  const ProfilePage({
    super.key,
    required this.modelName,
    required this.effortLabel,
    required this.connectorsOn,
    required this.onSettings,
  });

  final String modelName;
  final String effortLabel;
  final int connectorsOn;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return RemyPage(
      title: 'Remy',
      children: [
        const SizedBox(height: 8),
        const Center(child: RemyAvatar(size: 96)),
        const SizedBox(height: 14),
        const Text(
          'Remy',
          textAlign: TextAlign.center,
          style: RemyText.greeting,
        ),
        const SizedBox(height: 4),
        Text(
          'Your assistant. Lives on this phone.',
          textAlign: TextAlign.center,
          style: RemyText.body.copyWith(color: RemyColors.text2),
        ),
        const SectionLabel('Setup'),
        SheetGroup(
          children: [
            _Fact('Model', modelName),
            _Fact('Effort', effortLabel),
            _Fact('Connectors', '$connectorsOn on'),
          ],
        ),
        const SectionLabel('Automations'),
        const SheetGroup(
          children: [
            SheetRowBox(
              children: [
                Expanded(
                  child: Text('No automations yet', style: RemyText.body),
                ),
              ],
            ),
          ],
        ),
        const SectionLabel('About'),
        const SheetGroup(
          children: [
            _Fact('Memory', 'Kept on this phone'),
            _Fact('Actions', 'Asks first'),
          ],
        ),
        const SizedBox(height: 12),
        SheetGroup(
          children: [
            Pressable(
              key: const Key('profile-settings'),
              radius: BorderRadius.circular(20),
              onTap: onSettings,
              builder: (context, pressed) => SheetRowBox(
                vertical: 12,
                children: [
                  Expanded(child: SheetRowLabel('Settings', pressed: pressed)),
                  const RemyIcon(
                    RemyIcons.arrowRight,
                    size: 16,
                    color: RemyColors.text2,
                    stroke: 1.5,
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.name, this.value);

  final String name;
  final String value;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: SheetRowBox(
        vertical: 12,
        children: [
          Text(name, style: RemyText.body),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: RemyText.body.copyWith(color: RemyColors.text2),
            ),
          ),
        ],
      ),
    );
  }
}
