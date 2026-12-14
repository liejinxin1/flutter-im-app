import '../models/friend_request_update.dart';
import '../models/user_profile.dart';

abstract interface class ContactRepository {
  Stream<FriendRequestUpdate> get friendRequestUpdates;

  Future<List<UserProfile>> loadContacts();
  Future<void> addContact(String userId);
  Future<void> acceptContactRequest(String userId);
  Future<void> declineContactRequest(String userId);
  Future<void> updateRemark(String userId, String remark);
  Future<void> deleteContact(String userId);
  Future<Set<String>> loadBlockedUserIds();
  Future<void> setBlocked(String userId, bool blocked);
  Future<void> acceptGroupInvitation(String groupId, String inviter);
  Future<void> declineGroupInvitation(String groupId, String inviter);
}
