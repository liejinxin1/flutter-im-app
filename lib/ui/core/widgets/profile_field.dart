import 'package:flutter/material.dart';

import '../localization/l10n.dart';
import '../theme/app_theme.dart';

/// A profile label and value, either a compact row or a card.
class ProfileField extends StatelessWidget {
  const ProfileField({
    super.key,
    required this.label,
    required this.value,
    this.emptyLabel,
    this.onCopy,
    this.card = false,
  });

  final String label;
  final String? value;
  final String? emptyLabel;
  final ValueChanged<String>? onCopy;

  /// Stacks the label above the value on a white rounded card.
  final bool card;

  @override
  Widget build(BuildContext context) {
    final shown = value?.trim();
    final missing = shown == null || shown.isEmpty;
    final display = missing ? (emptyLabel ?? context.l10n.notSpecified) : shown;
    if (card) return _card(display);
    return _row(context, display, missing ? null : shown);
  }

  Widget _row(BuildContext context, String display, String? copyable) {
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          SizedBox(
            width: 94,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.mutedText, fontSize: 16),
            ),
          ),
          Expanded(
            child: Text(
              display,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: copyable == null
                    ? AppColors.hint
                    : const Color(0xFF303440),
                fontSize: 16,
              ),
            ),
          ),
          if (onCopy != null && copyable != null)
            IconButton(
              tooltip: context.l10n.copy,
              onPressed: () => onCopy!(copyable),
              icon: const Icon(
                Icons.content_copy_rounded,
                size: 19,
                color: Color(0xFF303440),
              ),
            ),
        ],
      ),
    );
  }

  Widget _card(String display) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppColors.mutedText, fontSize: 12),
          ),
          const SizedBox(height: 6),
          Text(display, style: const TextStyle(fontSize: 15)),
        ],
      ),
    );
  }
}
