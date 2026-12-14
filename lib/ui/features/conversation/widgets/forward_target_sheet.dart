import 'package:flutter/material.dart';

import '../../../../domain/models/chat_conversation.dart';
import '../../../core/localization/l10n.dart';

/// Picks a conversation to receive forwarded messages.
class ForwardTargetSheet extends StatelessWidget {
  const ForwardTargetSheet({super.key, required this.conversations});

  final Future<List<ChatConversation>> conversations;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SizedBox(
      height: 360,
      child: FutureBuilder<List<ChatConversation>>(
        future: conversations,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snapshot.data ?? const <ChatConversation>[];
          if (items.isEmpty) {
            return Center(child: Text(context.l10n.noConversations));
          }
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final conversation = items[index];
              final name = conversation.name?.isNotEmpty == true
                  ? conversation.name!
                  : conversation.id;
              return ListTile(
                leading: CircleAvatar(
                  child: Text(
                    name.substring(0, 1).toUpperCase(),
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
                title: Text(name),
                subtitle: Text(conversation.id),
                onTap: () => Navigator.of(context).pop(conversation),
              );
            },
          );
        },
      ),
    ),
  );
}
