import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

/// iOS-style long-press layer: the screen blurs, and the pressed message
/// is painted again on top so it stays sharp.
class LiftedMessageOverlay extends StatelessWidget {
  const LiftedMessageOverlay({
    super.key,
    required this.animation,
    required this.messageRect,
    required this.outgoing,
    required this.fallbackAnchor,
    required this.onDismiss,
    required this.message,
    required this.menu,
  });

  final Animation<double> animation;
  final Rect? messageRect;
  final bool outgoing;
  final Offset fallbackAnchor;
  final VoidCallback onDismiss;
  final Widget message;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final rect = messageRect;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: onDismiss,
            behavior: HitTestBehavior.opaque,
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                final t = animation.value;
                return BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18 * t, sigmaY: 18 * t),
                  child: ColoredBox(
                    color: Color.fromRGBO(15, 23, 36, 0.18 * t),
                  ),
                );
              },
            ),
          ),
        ),
        if (rect != null)
          Positioned(
            left: rect.left,
            top: rect.top,
            width: rect.width,
            height: rect.height,
            child: IgnorePointer(child: message),
          ),
        FadeTransition(
          opacity: animation,
          child: CustomSingleChildLayout(
            delegate: rect == null
                ? _MenuAtPoint(anchor: fallbackAnchor)
                : _MenuBesideMessage(messageRect: rect, outgoing: outgoing),
            child: menu,
          ),
        ),
      ],
    );
  }
}

class _MenuBesideMessage extends SingleChildLayoutDelegate {
  const _MenuBesideMessage({required this.messageRect, required this.outgoing});

  final Rect messageRect;
  final bool outgoing;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: math.max(0, constraints.maxWidth - 16),
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final above = messageRect.top - childSize.height - 8;
    final below = messageRect.bottom + 8;
    final top = above >= 8
        ? above
        : below
              .clamp(8.0, math.max(8.0, size.height - childSize.height - 8))
              .toDouble();
    final preferred = outgoing
        ? messageRect.right - childSize.width - 12
        : messageRect.left + 12;
    final left = preferred
        .clamp(8.0, math.max(8.0, size.width - childSize.width - 8))
        .toDouble();
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(covariant _MenuBesideMessage oldDelegate) =>
      oldDelegate.messageRect != messageRect ||
      oldDelegate.outgoing != outgoing;
}

class _MenuAtPoint extends SingleChildLayoutDelegate {
  const _MenuAtPoint({required this.anchor});

  final Offset anchor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: math.max(0, constraints.maxWidth - 16),
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final left = (anchor.dx - childSize.width / 2)
        .clamp(8.0, math.max(8.0, size.width - childSize.width - 8))
        .toDouble();
    var top = anchor.dy - childSize.height - 10;
    if (top < 8) top = anchor.dy + 14;
    top = top
        .clamp(8.0, math.max(8.0, size.height - childSize.height - 8))
        .toDouble();
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(covariant _MenuAtPoint oldDelegate) =>
      oldDelegate.anchor != anchor;
}
