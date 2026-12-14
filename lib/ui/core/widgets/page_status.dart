import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Loading, retryable failure, and empty states shared by list pages.
class PageStatus extends StatelessWidget {
  const PageStatus({
    super.key,
    this.icon,
    required this.title,
    this.detail,
    this.action,
  }) : loading = false;

  const PageStatus.loading({super.key})
    : loading = true,
      icon = null,
      title = '',
      detail = null,
      action = null;

  final bool loading;
  final IconData? icon;
  final String title;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 44, color: AppColors.mutedText),
              const SizedBox(height: 16),
            ],
            if (title.isNotEmpty)
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.shell,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (detail != null && detail!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF777986), height: 1.4),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}
