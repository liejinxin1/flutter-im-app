import '../models/chat_conversation.dart';
import '../models/chat_message.dart';

abstract interface class ChatRepository {
  Stream<ChatMessage> get incomingMessages;
  Stream<ChatMessage> get messageUpdates;
  Stream<void> get conversationsChanged;

  /// IDs of conversations whose history was cleared on this device.
  Stream<String> get conversationCleared;

  Future<List<ChatConversation>> loadConversations();
  Future<ChatMessagePage> loadMessages(
    String conversationId, {
    ChatConversationKind kind = ChatConversationKind.direct,
    String? cursor,
    int limit = 30,
  });
  Future<ChatMessagePage> loadCachedMessages(
    String conversationId, {
    int limit = 30,
  });

  /// SDK messages already saved on this device, without a server history fetch.
  Future<ChatMessagePage> loadLocalMessages(
    String conversationId, {
    ChatConversationKind kind = ChatConversationKind.direct,
    String? cursor,
    int limit = 30,
  });
  Future<ChatMessage> sendText(
    String conversationId,
    String text, {
    ChatMessageQuote? quote,
    ChatConversationKind kind = ChatConversationKind.direct,
    required String clientId,
  });
  Future<ChatMessage> sendImage(
    String conversationId,
    String path, {
    ChatConversationKind kind = ChatConversationKind.direct,
    required String clientId,
  });
  Future<ChatMessage> sendVoice(
    String conversationId,
    String path, {
    required int durationSeconds,
    ChatConversationKind kind = ChatConversationKind.direct,
    required String clientId,
  });
  Future<ChatMessage> sendFile(
    String conversationId,
    String path, {
    String? fileName,
    int? fileSizeBytes,
    String? mimeType,
    ChatConversationKind kind = ChatConversationKind.direct,
    required String clientId,
  });
  Future<String?> downloadAttachment(ChatMessage message);

  /// Downloads the thumbnail of an image message and returns its local path.
  ///
  /// Returns `null` when the message carries no downloadable thumbnail.
  Future<String?> downloadThumbnail(ChatMessage message);
  Future<void> deleteMessages(
    List<ChatMessage> messages, {
    ChatConversationKind kind = ChatConversationKind.direct,
  });
  Future<void> recallMessage(ChatMessage message);

  /// Removes the conversation's history on this device.
  ///
  /// Server history older than the clear stays hidden, so turning network
  /// history on cannot bring the cleared messages back.
  Future<void> clearConversation(
    String conversationId, {
    ChatConversationKind kind = ChatConversationKind.direct,
  });
  Future<ChatMessage> forwardMessage(
    ChatMessage message,
    String toConversationId, {
    ChatConversationKind kind = ChatConversationKind.direct,
  });
  Future<void> markConversationRead(
    String conversationId, {
    ChatConversationKind kind = ChatConversationKind.direct,
  });

  /// Replays persisted outbox entries for [userId]. Safe to call repeatedly;
  /// failures stay queued for the next connectivity change.
  Future<void> flushOutbox(String userId);
}
