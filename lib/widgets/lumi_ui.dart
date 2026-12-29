import 'package:flutter/material.dart';

import '../theme/ir_theme.dart';
import 'bounce_tap.dart';

/// Returns bottom padding that reserves space for the floating GlassDock on
/// narrow screens, while avoiding extra dead space on desktop (`NavigationRail`).
double lumiDockBottomPadding(BuildContext context, {double extra = 24}) {
  final isDesktop = MediaQuery.sizeOf(context).width >= LumiDesign.desktopBreakpoint;
  final safeBottom = MediaQuery.paddingOf(context).bottom;
  return isDesktop ? safeBottom + extra : LumiDesign.dockBottomClearance;
}

/// Centers and constrains page content to [LumiDesign.maxContentWidth] on wide
/// screens while keeping full width on mobile.
class LumiConstrainedBody extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const LumiConstrainedBody({
    super.key,
    required this.child,
    this.maxWidth = LumiDesign.maxContentWidth,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Unified surface card with theme-aware border, light-mode shadow, and
/// optional [BounceTap] feedback.
class LumiCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool springMotion;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final Color? borderColor;
  final Color? backgroundColor;
  final bool showLightShadow;

  const LumiCard({
    super.key,
    required this.child,
    this.onTap,
    this.springMotion = true,
    this.padding,
    this.radius = LumiDesign.cardRadius,
    this.borderColor,
    this.backgroundColor,
    this.showLightShadow = true,
  });

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? p.panel,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? p.line),
        boxShadow: [
          if (showLightShadow && !p.isDark)
            const BoxShadow(
              color: Color(0x0D141428),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
    if (onTap == null) return box;
    return BounceTap(
      enabled: springMotion,
      onTap: onTap,
      child: box,
    );
  }
}

/// Unified network image with memory-friendly [cacheWidth], smooth fade-in,
/// and theme-aware error fallback.
class LumiNetworkImage extends StatelessWidget {
  final String url;
  final BoxFit fit;
  final int? cacheWidth;
  final double? width;
  final double? height;
  final IconData fallbackIcon;
  final double fallbackIconSize;

  const LumiNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.width,
    this.height,
    this.fallbackIcon = Icons.broken_image_outlined,
    this.fallbackIconSize = 24,
  });

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    if (url.isEmpty) {
      return ColoredBox(
        color: p.panelElevated,
        child: Center(
          child: Icon(fallbackIcon, color: p.ink3, size: fallbackIconSize),
        ),
      );
    }
    return Image.network(
      url,
      width: width,
      height: height,
      fit: fit,
      cacheWidth: cacheWidth,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded || disableAnim) return child;
        return AnimatedOpacity(
          opacity: frame == null ? 0 : 1,
          duration: LumiDesign.standard,
          curve: Curves.easeOut,
          child: child,
        );
      },
      errorBuilder: (_, __, ___) => ColoredBox(
        color: p.panelElevated,
        child: Center(
          child: Icon(fallbackIcon, color: p.ink3, size: fallbackIconSize),
        ),
      ),
    );
  }
}
