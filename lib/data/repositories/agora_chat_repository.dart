import 'dart:async';

import '../../domain/models/chat_conversation.dart';
import '../../domain/models/chat_message.dart';
import '../../domain/models/chat_message_envelope.dart';
import '../../domain/models/outbox_message.dart';
import '../../domain/repositories/chat_repository.dart';
import '../../domain/repositories/outbox_repository.dart';
import '../../domain/services/chat_service.dart';
import '../../domain/services/message_transport.dart';
import '../local/chat_cache.dart';
import '../services/chat_connection.dart';

/// Chat data entry point for ViewModels.
///
/// Responsibilities:
/// - map SDK calls to domain models (the service already does the mapping);
/// - cache the conversation list and newest message page for offline reads;
/// - persist sends in an outbox until the SDK acknowledges them;
/// - replay the outbox on reconnect.
class AgoraChatRepository implements ChatRepository {
  AgoraChatRepository(
    this._connection,
    this._cache,
    this._outbox, {
    this.transportMode = MessageTransportMode.native,
    this.uploader,
    this.customAttachmentKinds = const {
      ChatMessageKind.image,
      ChatMessageKind.voice,
      ChatMessageKind.file,
      ChatMessageKind.video,
    },
  });

  final ChatConnection _connection;
  final ChatCache _cache;
  final OutboxRepository _outbox;
  final MessageTransportMode transportMode;
  final AttachmentUploader? uploader;
  final Set<ChatMessageKind> customAttachmentKinds;
  final Set<String> _inFlight = {};

  ChatService get _service => _connection.service;

  @override
  Stream<ChatMessage> get incomingMessages => _connection.incomingMessages;
  @override
  Stream<ChatMessage> get messageUpdates => _connection.messageUpdates;
  @override
  Stream<void> get conversationsChanged => _connection.conversationsChanged;
  @override
  Stream<String> get conversationCleared => _connection.conversationCleared;

  @override
  Future<List<ChatConversation>> loadConversations() async {
    final userId = _service.currentUserId ?? '';
    try {
      final conversations = await _service.loadConversations();
      if (userId.isNotEmpty) {
        unawaited(_cache.saveConversations(userId, conversations));
      }
      return conversations;
    } catch (error) {
      if (userId.isNotEmpty) {
        final cached = await _cache.loadConversations(userId);
        if (cached.isNotEmpty) return cached;
      }
      rethrow;
    }
  }

  @override
  Future<ChatMessagePage> loadCachedMessages(
    String conversationId, {
    int limit = 30,
  }) async {
    final userId = _service.currentUserId ?? '';
    if (userId.isEmpty) {
      return const ChatMessagePage(items: [], cursor: null, hasMore: false);
    }
    final page = await _cache.loadMessages(
      userId,
      conversationId,
      limit: limit,
    );
    var items = page.items;
    try {
      items = await _service.withLocalAttachmentPaths(conversationId, items);
    } catch (_) {
      items = page.items;
    }
    if (_attachmentPathsChanged(page.items, items)) {
      unawaited(_cache.saveMessages(userId, conversationId, items));
      for (final message in items) {
        unawaited(_rememberAttachment(userId, message));
      }
    }
    return ChatMessagePage(items: items, cursor: null, hasMore: false);
  }

  @override
  Future<ChatMessagePage> loadLocalMessages(
    String conversationId, {
    ChatConversationKind kind = ChatConversationKind.direct,
    String? cursor,
    int limit = 30,
  }) async {
    final userId = _service.currentUserId ?? '';
    final page = await _service.loadLocalMessages(
      conversationId,
      kind: kind,
      cursor: cursor,
      limit: limit,
    );
    final withPaths = await _cache.mergeAttachmentPaths(userId, page.items);
    final items = await _cache.applyOverrides(
      userId,
      conversationId,
      withPaths,
    );
    if (userId.isNotEmpty && items.isNotEmpty) {
      unawaited(_cache.saveMessages(userId, conversationId, items));
    }
    return ChatMessagePage(
      items: items,
      cursor: page.cursor,
      hasMore: page.hasMore,
    );
  }

  @override
  Future<ChatMessagePage> loadMessages(
    String conversationId, {
    ChatConversationKind kind = ChatConversationKind.direct,
    String? cursor,
    int limit = 30,
  }) async {
    final userId = _service.currentUserId ?? '';
    try {
      final page = await _service.loadMessages(
        conversationId,
        kind: kind,
        cursor: cursor,
        limit: limit,
      );
      // Server history carries no local attachment paths; restore the ones
      // this device already downloaded so images stay visible after re-entry.
      final withPaths = await _cache.mergeAttachmentPaths(userId, page.items);
      final items = await _cache.applyOverrides(
        userId,
        conversationId,
        withPaths,
      );
      if (userId.isNotEmpty) {
        unawaited(_cache.saveMessages(userId, conversationId, items));
      }
      return ChatMessagePage(
        items: items,
        cursor: page.cursor,
        hasMore: page.hasMore,
      );
    } catch (error) {
      if (cursor == null && userId.isNotEmpty) {
        final cached = await _cache.loadMessages(userId, conversationId);
        if (cached.items.isNotEmpty) return cached;
      }
      rethrow;
    }
  }

  @override
  Future<ChatMessage> sendText(
    String conversationId,
    String text, {
    ChatMessageQuote? quote,
    ChatConversationKind kind = ChatConversationKind.direct,
    required String clientId,
  }) => _sendWithOutbox(
    conversationId,
    TextMessageContent(text, quote: quote),
    kind: kind,
    clientId: clientId,
  );

  @override
  Future<ChatMessage> sendImage(
    String conversationId,
    String path, {
    ChatConversationKind kind = ChatConversationKind.direct,
    required String clientId,
  }) => _sendWithOutbox(
    conversationId,
    ImageMessageContent(localPath: path),
    kind: kind,
    clientId: clientId,
  );

  @override
  Future<ChatMessage> sendVoice(
    String conversationId,
    String path, {
    required int durationSeconds,
    ChatConversationKind kind = ChatConversationKind.direct,
    required String clientId,
  }) => _sendWithOutbox(
    conversationId,
    VoiceMessageContent(localPath: path, durationSeconds: durationSeconds),
    kind: kind,
    clientId: clientId,
  );

  @override
  Future<ChatMessage> sendFile(
    String conversationId,
    String path, {
    String? fileName,
    int? fileSizeBytes,
    String? mimeType,
    ChatConversationKind kind = ChatConversationKind.direct,
    required String clientId,
  }) => _sendWithOutbox(
    conversationId,
    FileMessageContent(
      localPath: path,
      fileName: fileName,
      fileSizeBytes: fileSizeBytes ?? 0,
      mimeType: mimeType,
    ),
    kind: kind,
    clientId: clientId,
  );

  Future<ChatMessage> _sendWithOutbox(
    String conversationId,
    ChatMessageContent content, {
    required ChatConversationKind kind,
    required String clientId,
  }) async {
    final userId = _service.currentUserId ?? '';
    await _saveOutbox(
      userId,
      OutboxMessage(
        clientId: clientId,
        conversationId: conversationId,
        senderId: userId,
        content: content,
        conversationKind: kind,
        createdAt: DateTime.now(),
      ),
    );
    return _withSendLock(clientId, () async {
      final sent = await _sendContent(
        conversationId,
        content,
        kind: kind,
        clientId: clientId,
      );
      final remembered = sent.copyWith(
        clientId: sent.clientId ?? clientId,
        content: mergeChatMessageContent(content, sent.content),
      );
      await _removeOutbox(userId, clientId);
      await _cacheMessage(userId, remembered);
      await _rememberAttachment(userId, remembered);
      return remembered;
    });
  }

  Future<void> _cacheMessage(String userId, ChatMessage message) async {
    if (userId.isEmpty) return;
    try {
      final page = await _cache.loadMessages(userId, message.conversationId);
      final messages = [
        ...page.items.where((item) => item.id != message.id),
        message,
      ]..sort((a, b) => a.sentAt.compareTo(b.sentAt));
      await _cache.saveMessages(userId, message.conversationId, messages);
    } catch (_) {
      // A cache write must never fail the user's send.
    }
  }

  Future<ChatMessage> _sendContent(
    String conversationId,
    ChatMessageContent content, {
    required ChatConversationKind kind,
    required String clientId,
  }) async {
    return switch (content) {
      TextMessageContent content => _sendTextContent(
        conversationId,
        content,
        kind: kind,
        clientId: clientId,
      ),
      ImageMessageContent() ||
      VoiceMessageContent() ||
      FileMessageContent() => _sendAttachment(
        conversationId,
        content as AttachmentMessageContent,
        kind: kind,
        clientId: clientId,
      ),
      _ => throw UnsupportedError(
        'Sending ${content.kind.name} messages is not supported yet.',
      ),
    };
  }

  Future<ChatMessage> _sendTextContent(
    String conversationId,
    TextMessageContent content, {
    required ChatConversationKind kind,
    required String clientId,
  }) {
    // Native text has no structured quote field. A quoted text is therefore
    // sent through the app envelope even in native mode.
    if (transportMode == MessageTransportMode.native && content.quote == null) {
      return _service.sendText(
        conversationId,
        content.text,
        kind: kind,
        clientId: clientId,
      );
    }
    return _sendEnvelope(
      conversationId,
      content,
      kind: kind,
      clientId: clientId,
    );
  }

  Future<ChatMessage> _sendAttachment(
    String conversationId,
    AttachmentMessageContent content, {
    required ChatConversationKind kind,
    required String clientId,
  }) async {
    if (transportMode == MessageTransportMode.native ||
        !customAttachmentKinds.contains(content.kind)) {
      return _sendNativeAttachment(
        conversationId,
        content,
        kind: kind,
        clientId: clientId,
      );
    }

    final localPath = content.localPath;
    if (localPath == null || localPath.isEmpty) {
      throw StateError('Attachment local path is missing.');
    }

    final currentUploader = uploader;
    if (currentUploader != null) {
      final uploaded = await currentUploader.upload(
        AttachmentUploadRequest(
          localPath: localPath,
          kind: content.kind,
          fileName: content is FileMessageContent ? content.fileName : null,
          mimeType: content is FileMessageContent ? content.mimeType : null,
        ),
      );
      if (uploaded != null) {
        return _sendEnvelope(
          conversationId,
          _withRemoteUrl(content, uploaded),
          kind: kind,
          clientId: clientId,
        );
      }
    }

    if (transportMode == MessageTransportMode.custom) {
      throw StateError(
        'Custom attachment transport requires an AttachmentUploader.',
      );
    }
    // Hybrid: no OSS yet, use the native SDK message type.
    return _sendNativeAttachment(
      conversationId,
      content,
      kind: kind,
      clientId: clientId,
    );
  }

  Future<ChatMessage> _sendEnvelope(
    String conversationId,
    ChatMessageContent content, {
    required ChatConversationKind kind,
    required String clientId,
  }) {
    final envelope = ChatMessageEnvelope(clientId: clientId, content: content);
    return _service.sendCustom(
      conversationId,
      appMessageEvent,
      {'payload': envelope.encode()},
      kind: kind,
      clientId: clientId,
    );
  }

  Future<ChatMessage> _sendNativeAttachment(
    String conversationId,
    AttachmentMessageContent content, {
    required ChatConversationKind kind,
    required String clientId,
  }) {
    if (content is ImageMessageContent) {
      return _service.sendImage(
        conversationId,
        content.localPath ?? '',
        kind: kind,
        clientId: clientId,
      );
    }
    if (content is VoiceMessageContent) {
      return _service.sendVoice(
        conversationId,
        content.localPath ?? '',
        durationSeconds: content.durationSeconds,
        kind: kind,
        clientId: clientId,
      );
    }
    if (content is FileMessageContent) {
      return _service.sendFile(
        conversationId,
        content.localPath ?? '',
        fileName: content.fileName,
        fileSize: content.fileSizeBytes,
        kind: kind,
        clientId: clientId,
      );
    }
    throw UnsupportedError('Unsupported native attachment type.');
  }

  ChatMessageContent _withRemoteUrl(
    AttachmentMessageContent content,
    AttachmentUploadResult uploaded,
  ) {
    if (content is ImageMessageContent) {
      return ImageMessageContent(
        remotePath: uploaded.url,
        width: content.width,
        height: content.height,
      );
    }
    if (content is VoiceMessageContent) {
      return VoiceMessageContent(
        remotePath: uploaded.url,
        durationSeconds: content.durationSeconds,
      );
    }
    if (content is FileMessageContent) {
      return FileMessageContent(
        remotePath: uploaded.url,
        fileName: uploaded.fileName ?? content.fileName,
        fileSizeBytes: uploaded.fileSizeBytes ?? content.fileSizeBytes,
        mimeType: uploaded.mimeType ?? content.mimeType,
      );
    }
    if (content is VideoMessageContent) {
      return VideoMessageContent(
        remotePath: uploaded.url,
        durationSeconds: content.durationSeconds,
        width: content.width,
        height: content.height,
      );
    }
    return content;
  }

  @override
  Future<String?> downloadAttachment(ChatMessage message) async {
    final path = await _service.downloadAttachment(message.id);
    if (path != null && path.isNotEmpty) {
      await _rememberAttachment(
        _service.currentUserId ?? '',
        message.copyWith(
          content: message.content.withAttachmentPaths(localPath: path),
        ),
      );
    }
    return path;
  }

  @override
  Future<String?> downloadThumbnail(ChatMessage message) async {
    final path = await _service.downloadThumbnail(message.id);
    if (path != null && path.isNotEmpty) {
      await _rememberAttachment(
        _service.currentUserId ?? '',
        message.copyWith(
          content: message.content.withAttachmentPaths(
            thumbnailLocalPath: path,
          ),
        ),
      );
    }
    return path;
  }

  Future<void> _rememberAttachment(String userId, ChatMessage message) async {
    await _cache.saveAttachmentPath(
      userId,
      message.id,
      localPath: message.localPath,
      thumbnailLocalPath: message.thumbnailLocalPath,
    );
    final clientId = message.clientId;
    if (clientId != null && clientId.isNotEmpty && clientId != message.id) {
      await _cache.saveAttachmentPath(
        userId,
        clientId,
        localPath: message.localPath,
        thumbnailLocalPath: message.thumbnailLocalPath,
      );
    }
  }

  bool _attachmentPathsChanged(
    List<ChatMessage> before,
    List<ChatMessage> after,
  ) {
    if (before.length != after.length) return true;
    for (var index = 0; index < before.length; index++) {
      if (before[index].localPath != after[index].localPath ||
          before[index].thumbnailLocalPath != after[index].thumbnailLocalPath) {
        return true;
      }
    }
    return false;
  }

  @override
  Future<void> deleteMessages(
    List<ChatMessage> messages, {
    ChatConversationKind kind = ChatConversationKind.direct,
  }) async {
    if (messages.isEmpty) return;
    final userId = _service.currentUserId ?? '';
    for (final message in messages) {
      try {
        await _service.deleteMessage(
          message.conversationId,
          message.id,
          kind: kind,
        );
      } catch (_) {
        // Deleting locally should still proceed if the SDK has already removed
        // the message or is offline.
      }
      final clientId = message.clientId;
      if (clientId != null && clientId.isNotEmpty) {
        await _removeOutbox(userId, clientId);
      }
    }
    if (userId.isNotEmpty) {
      final byConversation = <String, Set<String>>{};
      for (final message in messages) {
        byConversation
            .putIfAbsent(message.conversationId, () => <String>{})
            .add(message.id);
      }
      for (final entry in byConversation.entries) {
        await _cache.removeMessages(userId, entry.key, entry.value);
      }
    }
  }

  @override
  Future<void> recallMessage(ChatMessage message) async {
    await _service.recallMessage(message.id);
    final userId = _service.currentUserId ?? '';
    await _cache.markRecalled(userId, message.conversationId, message.id);
  }

  @override
  Future<void> clearConversation(
    String conversationId, {
    ChatConversationKind kind = ChatConversationKind.direct,
  }) async {
    final userId = _service.currentUserId ?? '';
    final clearedAt = DateTime.now();
    try {
      await _service.clearConversation(conversationId, kind: kind);
    } catch (_) {
      // The local history still has to disappear when the backend is offline.
    }
    if (userId.isNotEmpty) {
      await _cache.clearConversation(userId, conversationId, clearedAt);
      final pending = await _outbox.load(
        userId,
        conversationId: conversationId,
      );
      for (final entry in pending) {
        await _removeOutbox(userId, entry.clientId);
      }
    }
    _connection.notifyConversationCleared(conversationId);
  }

  @override
  Future<ChatMessage> forwardMessage(
    ChatMessage message,
    String toConversationId, {
    ChatConversationKind kind = ChatConversationKind.direct,
  }) {
    final clientId = 'forward-${DateTime.now().microsecondsSinceEpoch}';
    return switch (message.content) {
      TextMessageContent(:final text, :final quote) => sendText(
        toConversationId,
        text,
        quote: quote,
        kind: kind,
        clientId: clientId,
      ),
      ImageMessageContent(:final localPath) => sendImage(
        toConversationId,
        _requireForwardPath(localPath),
        kind: kind,
        clientId: clientId,
      ),
      VoiceMessageContent(:final localPath, :final durationSeconds) =>
        sendVoice(
          toConversationId,
          _requireForwardPath(localPath),
          durationSeconds: durationSeconds,
          kind: kind,
          clientId: clientId,
        ),
      FileMessageContent(:final localPath, :final fileName) => sendFile(
        toConversationId,
        _requireForwardPath(localPath),
        fileName: fileName,
        kind: kind,
        clientId: clientId,
      ),
      _ => throw UnsupportedError(
        'Forwarding ${message.content.kind.name} messages is not supported.',
      ),
    };
  }

  String _requireForwardPath(String? path) {
    if (path == null || path.isEmpty) {
      throw StateError('附件尚未下载，暂时无法转发。');
    }
    return path;
  }

  @override
  Future<void> markConversationRead(
    String conversationId, {
    ChatConversationKind kind = ChatConversationKind.direct,
  }) async {
    await _service.markConversationRead(conversationId, kind: kind);
    _connection.notifyConversationsChanged();
  }

  @override
  Future<void> flushOutbox(String userId) async {
    if (userId.isEmpty || _service.currentUserId != userId) return;
    final entries = await _outbox.load(userId);
    for (final entry in entries) {
      if (entry.senderId.isNotEmpty && entry.senderId != userId) continue;
      if (_inFlight.contains(entry.clientId)) continue;
      try {
        final sent = await _withSendLock(
          entry.clientId,
          () => _sendOutboxEntry(entry),
        );
        await _removeOutbox(userId, entry.clientId);
        _connection.notifyMessageUpdate(sent);
      } catch (_) {
        // Keep the entry queued for the next connectivity change.
      }
    }
  }

  Future<ChatMessage> _sendOutboxEntry(OutboxMessage entry) => _sendContent(
    entry.conversationId,
    entry.content,
    kind: entry.conversationKind,
    clientId: entry.clientId,
  );

  Future<T> _withSendLock<T>(
    String clientId,
    Future<T> Function() action,
  ) async {
    if (!_inFlight.add(clientId)) {
      throw StateError('该消息正在发送，请稍候');
    }
    try {
      return await action();
    } finally {
      _inFlight.remove(clientId);
    }
  }

  Future<void> _saveOutbox(String userId, OutboxMessage message) async {
    if (userId.isEmpty) return;
    try {
      await _outbox.save(userId, message);
    } catch (_) {
      // A storage failure must not prevent the send attempt.
    }
  }

  Future<void> _removeOutbox(String userId, String clientId) async {
    if (userId.isEmpty) return;
    try {
      await _outbox.remove(userId, clientId);
    } catch (_) {
      // Best-effort removal; a later successful replay can clean it up.
    }
  }
}
