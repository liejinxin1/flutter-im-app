import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../layout/app_layout.dart';
import '../system_ui/app_system_ui.dart';
import '../theme/app_theme.dart';
import 'gradient_header.dart';

/// Gradient header, optional back button, and a centered content frame.
///
/// Tab pages inside the shell use [embedded] so they do not add a second
/// scaffold. Pushed routes leave it false and pass [onBack].
class FeaturePage extends StatelessWidget {
  const FeaturePage({
    super.key,
    required this.title,
    required this.child,
    this.onBack,
    this.leading,
    this.trailing,
    this.maxWidth = AppContentWidth.form,
    this.embedded = false,
  });

  final String title;
  final Widget child;
  final VoidCallback? onBack;
  final Widget? leading;
  final Widget? trailing;
  final double maxWidth;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        GradientHeader(
          title: title,
          leading:
              leading ??
              (onBack == null ? null : HeaderBackButton(onPressed: onBack!)),
          trailing: trailing,
        ),
        Expanded(
          child: AppContentFrame(maxWidth: maxWidth, child: child),
        ),
      ],
    );
    if (embedded) {
      return ColoredBox(color: AppColors.canvas, child: body);
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppSystemUi.lightStatus,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        bottomNavigationBar: const SystemNavBarInset(),
        body: body,
      ),
    );
  }
}

class HeaderBackButton extends StatelessWidget {
  const HeaderBackButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: Colors.white.withValues(alpha: .18),
    ),
    icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
  );
}
