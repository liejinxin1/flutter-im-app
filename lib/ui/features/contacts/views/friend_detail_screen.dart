import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../domain/repositories/chat_repository.dart';
import '../../../../domain/repositories/contact_repository.dart';
import '../../../../domain/repositories/profile_repository.dart';
import '../../../core/localization/app_error.dart';
import '../../../core/localization/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feature_page.dart';
import '../../../core/widgets/page_status.dart';
import '../../../core/widgets/user_avatar.dart';
import '../view_models/friend_detail_view_model.dart';
import '../widgets/remark_dialog.dart';

class FriendDetailScreen extends StatefulWidget {
  const FriendDetailScreen({
    super.key,
    required this.userId,
    required this.profiles,
    required this.contacts,
    required this.chat,
    required this.onOpenChat,
    this.onDeleted,
  });

  final String userId;
  final ProfileRepository profiles;
  final ContactRepository contacts;
  final ChatRepository chat;
  final ValueChanged<String> onOpenChat;
  final VoidCallback? onDeleted;

  @override
  State<FriendDetailScreen> createState() => _FriendDetailScreenState();
}

class _FriendDetailScreenState extends State<FriendDetailScreen> {
  late final FriendDetailViewModel _viewModel = FriendDetailViewModel(
    widget.profiles,
    widget.contacts,
    widget.chat,
    userId: widget.userId,
  );

  @override
  void initState() {
    super.initState();
    _viewModel.load();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FeaturePage(
      title: l10n.friendProfile,
      onBack: () => Navigator.pop(context),
      child: ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) {
          if (_viewModel.isLoading && _viewModel.profile == null) {
            return const PageStatus.loading();
          }
          final profile = _viewModel.profile;
          final name = profile?.displayName ?? widget.userId;
          final busy = _viewModel.isBusy;
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
            children: [
              _HeroCard(
                userId: widget.userId,
                name: name,
                avatarUrl: profile?.effectiveAvatarUrl,
                onCopyId: () => _copy(widget.userId),
                onMessage: busy ? null : () => widget.onOpenChat(widget.userId),
              ),
              const SizedBox(height: 14),
              _Panel(
                children: [
                  _DetailRow(
                    label: l10n.remark,
                    value: profile?.remark,
                    emptyLabel: l10n.noRemark,
                    onTap: busy ? null : _editRemark,
                  ),
                  _DetailRow(label: l10n.phone, value: profile?.phone),
                  _DetailRow(
                    label: l10n.gender,
                    value: switch (profile?.gender ?? 0) {
                      1 => l10n.male,
                      2 => l10n.female,
                      _ => null,
                    },
                  ),
                  _DetailRow(label: l10n.birthday, value: profile?.birthday),
                  _DetailRow(label: l10n.email, value: profile?.email),
                ],
              ),
              const SizedBox(height: 14),
              _Panel(
                children: [
                  _MenuRow(
                    icon: Icons.delete_sweep_outlined,
                    title: l10n.clearChatHistory,
                    destructive: true,
                    onTap: busy ? null : _clearHistory,
                  ),
                  _MenuRow(
                    icon: Icons.block_rounded,
                    title: _viewModel.isBlocked
                        ? l10n.unblockUser
                        : l10n.blockUser,
                    destructive: true,
                    onTap: busy
                        ? null
                        : () => _setBlocked(!_viewModel.isBlocked),
                    trailing: Switch(
                      value: _viewModel.isBlocked,
                      onChanged: busy ? null : _setBlocked,
                    ),
                  ),
                  _MenuRow(
                    icon: Icons.person_remove_outlined,
                    title: l10n.deleteFriend,
                    destructive: true,
                    onTap: busy ? null : _deleteFriend,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _editRemark() async {
    final value = await showDialog<String>(
      context: context,
      builder: (context) =>
          RemarkDialog(initialRemark: _viewModel.profile?.remark),
    );
    if (value == null || !mounted) return;
    final saved = await _viewModel.updateRemark(value);
    if (!mounted) return;
    _showResult(saved, context.l10n.remarkUpdated);
  }

  Future<void> _clearHistory() async {
    final l10n = context.l10n;
    final confirmed = await _confirm(
      title: l10n.clearChatHistory,
      message: l10n.clearChatHistoryMessage,
      action: l10n.confirm,
    );
    if (!confirmed || !mounted) return;
    final cleared = await _viewModel.clearChatHistory();
    if (!mounted) return;
    _showResult(cleared, l10n.chatHistoryCleared);
  }

  Future<void> _setBlocked(bool blocked) async {
    final l10n = context.l10n;
    if (blocked) {
      final confirmed = await _confirm(
        title: l10n.blockUser,
        message: l10n.blockUserMessage,
        action: l10n.confirm,
      );
      if (!confirmed || !mounted) return;
    }
    final saved = await _viewModel.setBlocked(blocked);
    if (!mounted) return;
    _showResult(saved, blocked ? l10n.userBlocked : l10n.userUnblocked);
  }

  Future<void> _deleteFriend() async {
    final l10n = context.l10n;
    final confirmed = await _confirm(
      title: l10n.deleteFriend,
      message: l10n.deleteFriendMessage,
      action: l10n.deleteFriend,
    );
    if (!confirmed || !mounted) return;
    final deleted = await _viewModel.deleteFriend();
    if (!mounted || !deleted) {
      if (mounted) _showResult(false, '');
      return;
    }
    widget.onDeleted?.call();
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) =>
          _ConfirmDialog(title: title, message: message, action: action),
    );
    return result ?? false;
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    _showMessage(context.l10n.copied);
  }

  void _showResult(bool success, String message) {
    if (success) {
      _showMessage(message);
      return;
    }
    final error = _viewModel.error;
    _showMessage(
      error == null
          ? context.l10n.requestUpdateFailed
          : localizedError(context.l10n, error),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({
    required this.title,
    required this.message,
    required this.action,
  });

  final String title;
  final String message;
  final String action;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 36),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: Color(0xFF252936),
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              message,
              style: const TextStyle(
                color: Color(0xFF6E7482),
                fontSize: 14,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF4A5160),
                      minimumSize: const Size.fromHeight(46),
                      side: const BorderSide(color: Color(0xFFE6EDF2)),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(l10n.cancel),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFFDEBEC),
                      foregroundColor: const Color(0xFFD95656),
                      minimumSize: const Size.fromHeight(46),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      action,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.userId,
    required this.name,
    required this.onCopyId,
    required this.onMessage,
    this.avatarUrl,
  });

  final String userId;
  final String name;
  final String? avatarUrl;
  final VoidCallback onCopyId;
  final VoidCallback? onMessage;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFE9EEF2)),
    ),
    child: Column(
      children: [
        UserAvatar(
          userId: userId,
          radius: 42,
          foregroundImage: avatarUrl == null ? null : NetworkImage(avatarUrl!),
        ),
        const SizedBox(height: 14),
        Text(
          name,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: Color(0xFF252936),
          ),
        ),
        const SizedBox(height: 8),
        Material(
          color: const Color(0xFFF4F7FB),
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: onCopyId,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    userId,
                    style: const TextStyle(
                      color: AppColors.mutedText,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.content_copy_rounded,
                    size: 14,
                    color: AppColors.brandBlueLight,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: FilledButton.icon(
            onPressed: onMessage,
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
            label: Text(context.l10n.sendMessage),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brandBlueLight,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
              textStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(17),
      border: Border.all(color: const Color(0xFFE9EEF2)),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          for (var index = 0; index < children.length; index++) ...[
            if (index > 0)
              const Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: Color(0xFFF0F2F5),
              ),
            children[index],
          ],
        ],
      ),
    ),
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    this.value,
    this.emptyLabel,
    this.onTap,
  });

  final String label;
  final String? value;
  final String? emptyLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final shown = value?.trim();
    final missing = shown == null || shown.isEmpty;
    final display = missing ? (emptyLabel ?? context.l10n.notSpecified) : shown;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          child: Row(
            children: [
              Text(
                label,
                style: const TextStyle(color: Color(0xFF898E9B), fontSize: 14),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  display,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: missing ? AppColors.hint : const Color(0xFF303440),
                    fontSize: 15,
                  ),
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 2),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFFB8BDC5),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.destructive = false,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final VoidCallback? onTap;
  final bool destructive;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? const Color(0xFFD95656)
        : AppColors.brandBlueLight;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: destructive ? color : const Color(0xFF252936),
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              trailing ??
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Color(0xFFB8BDC5),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
