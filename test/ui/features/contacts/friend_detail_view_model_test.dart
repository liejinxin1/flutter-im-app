import 'package:agora_im_flutter/domain/models/user_profile.dart';
import 'package:agora_im_flutter/ui/features/contacts/view_models/friend_detail_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';

void main() {
  test('clears history, blocks, and deletes through repositories', () async {
    final profiles = FakeProfileRepository()
      ..profiles['peer'] = const UserProfile(userId: 'peer', nickname: 'Bobby');
    final contacts = FakeContactRepository();
    final chat = FakeChatRepository();
    final viewModel = FriendDetailViewModel(
      profiles,
      contacts,
      chat,
      userId: 'peer',
    );

    await viewModel.load();
    expect(viewModel.profile?.displayName, 'Bobby');
    expect(viewModel.isBlocked, isFalse);

    expect(await viewModel.clearChatHistory(), isTrue);
    expect(chat.clearedConversations, ['peer']);

    expect(await viewModel.setBlocked(true), isTrue);
    expect(contacts.blocked, {'peer'});
    expect(viewModel.isBlocked, isTrue);

    expect(await viewModel.deleteFriend(), isTrue);
    expect(contacts.deleted, ['peer']);
    expect(chat.clearedConversations, ['peer', 'peer']);

    viewModel.dispose();
  });
}
