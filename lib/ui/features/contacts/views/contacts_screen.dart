import 'package:flutter/material.dart';

import '../../../core/layout/app_layout.dart';
import '../../../core/localization/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feature_page.dart';
import '../../../core/widgets/page_status.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../../domain/models/user_profile.dart';
import '../view_models/contacts_view_model.dart';
import '../widgets/remark_dialog.dart';

class ContactsScreen extends StatelessWidget {
  const ContactsScreen({
    super.key,
    required this.viewModel,
    required this.onOpenConversation,
    this.onOpenProfile,
  });

  final ContactsViewModel viewModel;
  final ValueChanged<String> onOpenConversation;
  final ValueChanged<String>? onOpenProfile;

  @override
  Widget build(BuildContext context) => FeaturePage(
    title: context.l10n.contactsTitle,
    onBack: () => Navigator.pop(context),
    maxWidth: AppContentWidth.list,
    child: ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        if (viewModel.isLoading && viewModel.items.isEmpty) {
          return const PageStatus.loading();
        }
        if (viewModel.error != null && viewModel.items.isEmpty) {
          return PageStatus(
            icon: Icons.cloud_off_outlined,
            title: context.l10n.contactsLoadFailed,
            action: TextButton.icon(
              onPressed: viewModel.load,
              icon: const Icon(Icons.refresh),
              label: Text(context.l10n.retry),
            ),
          );
        }
        if (viewModel.items.isEmpty) {
          return RefreshIndicator(
            onRefresh: viewModel.load,
            child: ListView(
              children: [
                SizedBox(
                  height: MediaQuery.sizeOf(context).height * .45,
                  child: PageStatus(
                    icon: Icons.people_outline_rounded,
                    title: context.l10n.noContacts,
                  ),
                ),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: viewModel.load,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 10),
            itemCount: viewModel.items.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, indent: 78, color: AppColors.border),
            itemBuilder: (context, index) {
              final profile = viewModel.items[index];
              final avatarUrl = profile.effectiveAvatarUrl;
              return ListTile(
                onTap: () => onOpenConversation(profile.userId),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 6,
                ),
                leading: UserAvatar(
                  userId: profile.userId,
                  radius: 24,
                  foregroundImage: avatarUrl == null
                      ? null
                      : NetworkImage(avatarUrl),
                ),
                title: Text(profile.displayName),
                subtitle: Text(
                  profile.phone?.trim().isNotEmpty == true
                      ? profile.phone!.trim()
                      : profile.displayName == profile.userId
                      ? context.l10n.agoraChatContact
                      : '',
                ),
                trailing: PopupMenuButton<String>(
                  icon: const Icon(
                    Icons.more_vert_rounded,
                    color: AppColors.mutedText,
                  ),
                  itemBuilder: (context) => [
                    if (onOpenProfile != null)
                      PopupMenuItem(
                        value: 'profile',
                        child: Text(context.l10n.friendProfile),
                      ),
                    PopupMenuItem(
                      value: 'chat',
                      child: Text(context.l10n.sendMessage),
                    ),
                    PopupMenuItem(
                      value: 'remark',
                      child: Text(context.l10n.editRemark),
                    ),
                  ],
                  onSelected: (action) {
                    if (action == 'profile') {
                      onOpenProfile?.call(profile.userId);
                    } else if (action == 'chat') {
                      onOpenConversation(profile.userId);
                    } else {
                      _editRemark(context, profile);
                    }
                  },
                ),
              );
            },
          ),
        );
      },
    ),
  );

  Future<void> _editRemark(BuildContext context, UserProfile profile) async {
    final value = await showDialog<String>(
      context: context,
      builder: (context) => RemarkDialog(initialRemark: profile.remark),
    );
    if (value == null || !context.mounted) return;

    final success = await viewModel.updateRemark(profile.userId, value);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            success
                ? context.l10n.remarkUpdated
                : context.l10n.requestUpdateFailed,
          ),
        ),
      );
  }
}
