import 'package:flutter/widgets.dart';

import 'chats.dart';
import 'icons.dart';
import 'page.dart';
import 'pressable.dart';
import 'sheet.dart';
import 'tokens.dart';

/// Every chat, newest first. Tap one to go back into it.
class ChatsPage extends StatelessWidget {
  const ChatsPage({
    super.key,
    required this.chats,
    required this.currentId,
    required this.onOpen,
    required this.onNew,
  });

  final List<Chat> chats;
  final int currentId;
  final ValueChanged<int> onOpen;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    return RemyPage(
      title: 'Chats',
      trailing: RemyIconButton(
        key: const Key('chats-new'),
        icon: RemyIcons.compose,
        label: 'New chat',
        raised: true,
        onTap: onNew,
      ),
      children: [
        SheetGroup(
          children: [
            for (final chat in chats)
              Pressable(
                key: Key('chat-${chat.id}'),
                selected: chat.id == currentId,
                radius: BorderRadius.circular(20),
                onTap: () => onOpen(chat.id),
                builder: (context, pressed) => SheetRowBox(
                  minHeight: 61,
                  vertical: 10,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SheetRowLabel(chat.title, pressed: pressed),
                          const SizedBox(height: 2),
                          Text(
                            chat.preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: RemyText.blurb,
                          ),
                        ],
                      ),
                    ),
                    if (chat.id == currentId)
                      const Padding(
                        padding: EdgeInsets.only(left: 8),
                        child: RemyIcon(
                          RemyIcons.tick,
                          size: 18,
                          color: RemyColors.check,
                          stroke: 1.8,
                        ),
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
