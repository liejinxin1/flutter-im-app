import 'chat_message.dart';

/// Collapses one logical send that was stored twice.
///
/// A send is first cached under the optimistic id (`id == clientId`) and later
/// again under the SDK id. Both rows share [ChatMessage.clientId]. Re-entering
/// the chat paints the cache before the network page arrives, so both copies
/// must already be one message here.
List<ChatMessage> dedupeChatMessages(List<ChatMessage> messages) {
  final byClientId = <String, ChatMessage>{};
  final withoutClientId = <String, ChatMessage>{};
  for (final message in messages) {
    final clientId = message.clientId;
    if (clientId != null && clientId.isNotEmpty) {
      _keep(byClientId, clientId, message);
    } else {
      _keep(withoutClientId, message.id, message);
    }
  }

  final byId = <String, ChatMessage>{};
  for (final message in [...byClientId.values, ...withoutClientId.values]) {
    _keep(byId, message.id, message);
  }
  final result = byId.values.toList(growable: false)
    ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
  return result;
}

/// Keeps the further-along copy, but copies a local file path from the other
/// one. Server history often has no path, and dropping it is what makes a
/// re-opened chat paint the undownloaded placeholder first.
void _keep(Map<String, ChatMessage> map, String key, ChatMessage message) {
  final current = map[key];
  if (current == null) {
    map[key] = message;
    return;
  }
  final candidateWins = _prefer(message, current);
  final preferred = candidateWins ? message : current;
  final other = candidateWins ? current : message;
  map[key] = preferred.copyWith(
    content: mergeChatMessageContent(other.content, preferred.content),
  );
}

bool _prefer(ChatMessage candidate, ChatMessage current) {
  final candidateRank = _deliveryRank(candidate.deliveryState);
  final currentRank = _deliveryRank(current.deliveryState);
  if (candidateRank != currentRank) return candidateRank > currentRank;
  final candidateIsServerCopy = candidate.id != candidate.clientId;
  final currentIsServerCopy = current.id != current.clientId;
  if (candidateIsServerCopy != currentIsServerCopy) {
    return candidateIsServerCopy;
  }
  return !candidate.sentAt.isBefore(current.sentAt);
}

int _deliveryRank(ChatMessageDeliveryState state) => switch (state) {
  ChatMessageDeliveryState.created || ChatMessageDeliveryState.sending => 0,
  ChatMessageDeliveryState.failed => 1,
  ChatMessageDeliveryState.sent => 2,
  ChatMessageDeliveryState.delivered => 3,
  ChatMessageDeliveryState.read => 4,
};
