import 'package:agora_im_flutter/data/local/chat_cache.dart';
import 'package:agora_im_flutter/data/local/chat_message_store.dart';
import 'package:agora_im_flutter/domain/models/chat_conversation.dart';
import 'package:agora_im_flutter/domain/models/chat_message.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

void main() {
  group('ChatCache', () {
    test('round-trips conversation and message snapshots', () async {
      final store = MemoryLocalStore();
      final cache = ChatCache(store);
      final conversation = ChatConversation(
        id: 'peer',
        name: 'Bob',
        kind: ChatConversationKind.direct,
        lastMessage: 'hello',
        lastActivity: DateTime(2026),
        unreadCount: 2,
        isPinned: false,
        avatarUrl: 'https://example.com/bob.png',
      );
      final message = ChatMessage(
        id: 'm1',
        conversationId: 'peer',
        senderId: 'peer',
        text: 'hello',
        sentAt: DateTime(2026),
        deliveryState: ChatMessageDeliveryState.sent,
        isOutgoing: false,
        kind: ChatMessageKind.text,
      );

      await cache.saveConversations('alice', [conversation]);
      await cache.saveMessages('alice', 'peer', [message]);

      final conversations = await cache.loadConversations('alice');
      final page = await cache.loadMessages('alice', 'peer');

      expect(conversations, hasLength(1));
      expect(conversations.single.name, 'Bob');
      expect(conversations.single.avatarUrl, 'https://example.com/bob.png');
      expect(page.items, hasLength(1));
      expect(page.items.single.text, 'hello');
      expect(page.hasMore, isFalse);
    });

    test('keeps deleted messages hidden after a server refresh', () async {
      final store = MemoryLocalStore();
      final cache = ChatCache(store);
      final messages = [
        ChatMessage(
          id: 'm1',
          conversationId: 'peer',
          senderId: 'peer',
          text: 'delete me',
          sentAt: DateTime(2026),
          deliveryState: ChatMessageDeliveryState.sent,
          isOutgoing: false,
          kind: ChatMessageKind.text,
        ),
        ChatMessage(
          id: 'm2',
          conversationId: 'peer',
          senderId: 'peer',
          text: 'keep me',
          sentAt: DateTime(2026, 1, 2),
          deliveryState: ChatMessageDeliveryState.sent,
          isOutgoing: false,
          kind: ChatMessageKind.text,
        ),
      ];
      await cache.saveMessages('alice', 'peer', messages);
      await cache.removeMessages('alice', 'peer', {'m1'});

      expect((await cache.loadMessages('alice', 'peer')).items, hasLength(1));
      expect(
        (await cache.applyOverrides('alice', 'peer', messages)).single.id,
        'm2',
      );

      await cache.saveMessages('alice', 'peer', messages);
      final page = await cache.loadMessages('alice', 'peer');
      expect(page.items.map((message) => message.id), ['m2']);
    });

    test(
      'restores recall state instead of the original message body',
      () async {
        final store = MemoryLocalStore();
        final cache = ChatCache(store);
        final original = ChatMessage(
          id: 'm1',
          conversationId: 'peer',
          senderId: 'me',
          text: 'recall me',
          sentAt: DateTime(2026),
          deliveryState: ChatMessageDeliveryState.sent,
          isOutgoing: true,
          kind: ChatMessageKind.text,
        );
        await cache.saveMessages('alice', 'peer', [original]);
        await cache.markRecalled('alice', 'peer', 'm1');

        final cached = await cache.loadMessages('alice', 'peer');
        expect(cached.items.single.content, isA<SystemMessageContent>());
        expect(
          (cached.items.single.content as SystemMessageContent).systemType,
          'recall',
        );

        final server = await cache.applyOverrides('alice', 'peer', [original]);
        expect(server.single.content, isA<SystemMessageContent>());
      },
    );

    test('retains cached history without a conversation cap', () async {
      final store = MemoryLocalStore();
      final cache = ChatCache(store);
      for (var i = 0; i < 81; i++) {
        await cache.saveMessages('alice', 'conv-$i', [
          ChatMessage(
            id: 'm-$i',
            conversationId: 'conv-$i',
            senderId: 'peer',
            text: 'message $i',
            sentAt: DateTime(2026, 1, 1, 0, i),
            deliveryState: ChatMessageDeliveryState.sent,
            isOutgoing: false,
            kind: ChatMessageKind.text,
          ),
        ]);
      }

      expect((await cache.loadMessages('alice', 'conv-0')).items, hasLength(1));
      expect(
        (await cache.loadMessages('alice', 'conv-80')).items,
        hasLength(1),
      );
    });

    test('never returns another account cache', () async {
      final store = MemoryLocalStore();
      final cache = ChatCache(store);
      await cache.saveConversations('alice', [
        const ChatConversation(
          id: 'peer',
          name: 'Bob',
          kind: ChatConversationKind.direct,
          lastMessage: 'secret',
          lastActivity: null,
          unreadCount: 0,
          isPinned: false,
        ),
      ]);

      expect(await cache.loadConversations('bob'), isEmpty);
      expect((await cache.loadMessages('bob', 'peer')).items, isEmpty);
    });

    test(
      'collapses a local send and the server copy that share a clientId',
      () async {
        final store = MemoryLocalStore();
        final messages = _UpsertMessageStore();
        final cache = ChatCache(store, messageStore: messages);
        final local = ChatMessage(
          id: 'local-1',
          conversationId: 'peer',
          senderId: 'alice',
          text: 'hello',
          sentAt: DateTime(2026, 1, 1, 10),
          deliveryState: ChatMessageDeliveryState.sending,
          isOutgoing: true,
          clientId: 'local-1',
        );
        final server = ChatMessage(
          id: 'server-1',
          conversationId: 'peer',
          senderId: 'alice',
          text: 'hello',
          sentAt: DateTime(2026, 1, 1, 10, 0, 1),
          deliveryState: ChatMessageDeliveryState.sent,
          isOutgoing: true,
          clientId: 'local-1',
        );

        await cache.saveMessages('alice', 'peer', [local]);
        await cache.saveMessages('alice', 'peer', [server]);

        final page = await cache.loadMessages('alice', 'peer');
        expect(page.items.map((message) => message.id), ['server-1']);
        expect(messages.removed, contains('local-1'));
      },
    );

    test('keeps a picked image path when the server copy has none', () async {
      final store = MemoryLocalStore();
      final cache = ChatCache(store);
      final local = ChatMessage(
        id: 'local-1',
        conversationId: 'peer',
        senderId: 'alice',
        text: '',
        sentAt: DateTime(2026, 1, 1, 10),
        deliveryState: ChatMessageDeliveryState.sending,
        isOutgoing: true,
        kind: ChatMessageKind.image,
        localPath: '/tmp/photo.jpg',
        clientId: 'local-1',
      );
      final server = ChatMessage(
        id: 'server-1',
        conversationId: 'peer',
        senderId: 'alice',
        text: '',
        sentAt: DateTime(2026, 1, 1, 10, 0, 1),
        deliveryState: ChatMessageDeliveryState.sent,
        isOutgoing: true,
        kind: ChatMessageKind.image,
        clientId: 'local-1',
      );

      await cache.saveMessages('alice', 'peer', [local]);
      await cache.saveMessages('alice', 'peer', [server]);

      final page = await cache.loadMessages('alice', 'peer');
      expect(page.items.single.id, 'server-1');
      expect(page.items.single.localPath, '/tmp/photo.jpg');
    });

    test('restores a path saved under the optimistic client id', () async {
      final store = MemoryLocalStore();
      final cache = ChatCache(store);
      await cache.saveAttachmentPath(
        'alice',
        'local-1',
        thumbnailLocalPath: '/cache/thumb.jpg',
      );
      await cache.saveMessages('alice', 'peer', [
        ChatMessage(
          id: 'server-1',
          conversationId: 'peer',
          senderId: 'alice',
          text: '',
          sentAt: DateTime(2026),
          deliveryState: ChatMessageDeliveryState.sent,
          isOutgoing: true,
          kind: ChatMessageKind.image,
          clientId: 'local-1',
        ),
      ]);

      final page = await cache.loadMessages('alice', 'peer');

      expect(page.items.single.thumbnailLocalPath, '/cache/thumb.jpg');
    });

    test('returns a saved local image path on the next cache read', () async {
      final store = MemoryLocalStore();
      final cache = ChatCache(store);
      await cache.saveMessages('alice', 'peer', [
        ChatMessage(
          id: 'image-1',
          conversationId: 'peer',
          senderId: 'peer',
          text: '',
          sentAt: DateTime(2026),
          deliveryState: ChatMessageDeliveryState.sent,
          isOutgoing: false,
          kind: ChatMessageKind.image,
        ),
      ]);
      await cache.saveAttachmentPath(
        'alice',
        'image-1',
        localPath: '/cache/full.jpg',
        thumbnailLocalPath: '/cache/thumb.jpg',
      );

      final page = await cache.loadMessages('alice', 'peer');

      expect(page.items.single.localPath, '/cache/full.jpg');
      expect(page.items.single.thumbnailLocalPath, '/cache/thumb.jpg');
    });

    test('restores attachment paths merged into reloaded messages', () async {
      final store = MemoryLocalStore();
      final cache = ChatCache(store);
      await cache.saveAttachmentPath(
        'alice',
        'image-1',
        thumbnailLocalPath: '/cache/thumb.jpg',
      );
      await cache.saveAttachmentPath(
        'alice',
        'image-1',
        localPath: '/cache/full.jpg',
      );

      final paths = await cache.loadAttachmentPaths('alice');
      expect(paths['image-1']?['localPath'], '/cache/full.jpg');
      expect(paths['image-1']?['thumbnailLocalPath'], '/cache/thumb.jpg');

      final merged = await cache.mergeAttachmentPaths('alice', [
        ChatMessage(
          id: 'image-1',
          conversationId: 'peer',
          senderId: 'peer',
          text: '',
          sentAt: DateTime(2026),
          deliveryState: ChatMessageDeliveryState.sent,
          isOutgoing: false,
          kind: ChatMessageKind.image,
        ),
      ]);

      expect(merged.single.localPath, '/cache/full.jpg');
      expect(merged.single.thumbnailLocalPath, '/cache/thumb.jpg');
      expect(await cache.loadAttachmentPaths('bob'), isEmpty);
    });
  });
}

class _UpsertMessageStore implements ChatMessageStore {
  final Map<String, ChatMessage> messages = {};
  final List<String> removed = [];

  @override
  Future<List<ChatMessage>> load(
    String userId,
    String conversationId, {
    int limit = 60,
  }) async {
    final items = messages.values.toList()
      ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
    final start = items.length > limit ? items.length - limit : 0;
    return items.sublist(start);
  }

  @override
  Future<void> save(
    String userId,
    String conversationId,
    List<ChatMessage> messages,
  ) async {
    for (final message in messages) {
      this.messages[message.id] = message;
    }
  }

  @override
  Future<void> remove(
    String userId,
    String conversationId,
    Set<String> messageIds,
  ) async {
    removed.addAll(messageIds);
    messages.removeWhere((id, _) => messageIds.contains(id));
  }

  @override
  Future<void> clear(String userId, String conversationId) async {
    messages.clear();
  }
}
