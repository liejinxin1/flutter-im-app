import '../../../../domain/models/user_profile.dart';
import '../../../../domain/repositories/chat_repository.dart';
import '../../../../domain/repositories/contact_repository.dart';
import '../../../../domain/repositories/profile_repository.dart';
import '../../../core/localization/app_error.dart';
import '../../../core/view_model.dart';

/// Friend profile actions that must survive an SDK replacement.
///
/// The screen only renders this state. Clearing history, blocking, and
/// deleting a friend go through repository contracts, never the chat SDK.
class FriendDetailViewModel extends ViewModel {
  FriendDetailViewModel(
    this._profiles,
    this._contacts,
    this._chat, {
    required this.userId,
  });

  final String userId;
  final ProfileRepository _profiles;
  final ContactRepository _contacts;
  final ChatRepository _chat;

  UserProfile? profile;
  bool isLoading = true;
  bool isBusy = false;
  bool isBlocked = false;
  AppError? error;

  Future<void> load() async {
    isLoading = true;
    error = null;
    notifyListeners();
    profile = await _profiles.load(userId, forceRefresh: true);
    if (isDisposed) return;
    try {
      final blocked = await _contacts.loadBlockedUserIds();
      if (isDisposed) return;
      isBlocked = blocked.contains(userId);
    } catch (error) {
      if (isDisposed) return;
      this.error = AppError.from(error);
    }
    isLoading = false;
    notifyListeners();
  }

  Future<bool> updateRemark(String remark) => _run(() async {
    await _contacts.updateRemark(userId, remark);
    await _profiles.updateRemark(userId, remark);
    profile = (profile ?? UserProfile(userId: userId)).copyWith(remark: remark);
  });

  Future<bool> clearChatHistory() =>
      _run(() => _chat.clearConversation(userId));

  Future<bool> setBlocked(bool blocked) => _run(() async {
    await _contacts.setBlocked(userId, blocked);
    isBlocked = blocked;
  });

  /// Deletes the friendship after the local history watermark is in place.
  Future<bool> deleteFriend() => _run(() async {
    await _chat.clearConversation(userId);
    await _contacts.deleteContact(userId);
  });

  Future<bool> _run(Future<void> Function() action) async {
    if (isBusy || isDisposed) return false;
    isBusy = true;
    error = null;
    notifyListeners();
    try {
      await action();
      return !isDisposed;
    } catch (error) {
      if (!isDisposed) this.error = AppError.from(error);
      return false;
    } finally {
      if (!isDisposed) {
        isBusy = false;
        notifyListeners();
      }
    }
  }
}
