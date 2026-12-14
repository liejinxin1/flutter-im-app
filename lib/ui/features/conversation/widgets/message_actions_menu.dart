import 'package:flutter/material.dart';

import '../../../core/localization/l10n.dart';
import '../../../core/theme/app_theme.dart';

enum MessageAction { copy, quote, forward, recall, delete, select }

/// Horizontal action menu shown above a long-pressed message.
class MessageActionsMenu extends StatelessWidget {
  const MessageActionsMenu({
    super.key,
    required this.canCopy,
    required this.canRecall,
  });

  final bool canCopy;
  final bool canRecall;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canCopy)
              _Action(
                icon: Icons.copy_rounded,
                label: l10n.copy,
                action: MessageAction.copy,
              ),
            _Action(
              icon: Icons.format_quote_rounded,
              label: l10n.quote,
              action: MessageAction.quote,
            ),
            _Action(
              icon: Icons.forward_rounded,
              label: l10n.forward,
              action: MessageAction.forward,
            ),
            if (canRecall)
              _Action(
                icon: Icons.undo_rounded,
                label: l10n.recall,
                action: MessageAction.recall,
              ),
            _Action(
              icon: Icons.checklist_rounded,
              label: l10n.select,
              action: MessageAction.select,
            ),
            _Action(
              icon: Icons.delete_outline_rounded,
              label: l10n.delete,
              action: MessageAction.delete,
              color: AppColors.danger,
            ),
          ],
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.action,
    this.color,
  });

  final IconData icon;
  final String label;
  final MessageAction action;
  final Color? color;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => Navigator.of(context).pop(action),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 22, color: color ?? const Color(0xFF303440)),
          const SizedBox(height: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: color ?? const Color(0xFF303440),
            ),
          ),
        ],
      ),
    ),
  );
}
