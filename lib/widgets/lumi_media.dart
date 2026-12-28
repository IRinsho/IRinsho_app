import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import 'artwork_accent.dart';

class LumiFeatureArt extends StatelessWidget {
  final String url;
  final bool portrait;
  final AppSettings settings;
  const LumiFeatureArt({super.key, required this.url, required this.portrait, required this.settings});
  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    return ArtworkAccent(url: url, mode: settings.artworkMode, fixedColor: Color(settings.artworkColor), rawColor: true,
      builder: (_, accent) => ClipRRect(
        borderRadius: BorderRadius.circular(LumiDesign.panelRadius),
        child: AnimatedContainer(duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : LumiDesign.transition,
          color: Color.lerp(p.panel, accent, .14)!, child: url.isEmpty
          ? Center(child: Icon(Icons.movie_outlined, color: p.ink3, size: 36))
          : Stack(fit: StackFit.expand, children: [
            if (portrait) ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Image.network(url, fit: BoxFit.cover, cacheWidth: 480,
                errorBuilder: (_, __, ___) => const SizedBox.shrink())),
            if (portrait) const ColoredBox(color: Color(0x66000000)),
            Image.network(url, width: double.infinity, height: double.infinity,
              cacheWidth: portrait ? 480 : 960, fit: portrait ? BoxFit.contain : BoxFit.cover,
              frameBuilder: (context, child, frame, sync) => sync ? child : AnimatedOpacity(
                opacity: frame == null ? 0 : 1, duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero : LumiDesign.standard, child: child),
              errorBuilder: (_, __, ___) => Center(child: Icon(Icons.broken_image_outlined, color: p.ink3, size: 32))),
          ])),
      ));
  }
}

class LumiSectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  const LumiSectionHeader({super.key, required this.title, this.actionLabel, this.onAction});
  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    return Padding(padding: const EdgeInsets.fromLTRB(LumiDesign.page, 20, LumiDesign.page, 10),
      child: Row(children: [
        Expanded(child: Text(title, style: TextStyle(color: p.ink, fontSize: 22, fontWeight: FontWeight.w700))),
        if (onAction != null) TextButton(onPressed: onAction, child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(actionLabel ?? '查看全部'), const Icon(Icons.chevron_right_rounded, size: 18),
        ])),
      ]));
  }
}

class LumiPosterCard extends StatelessWidget {
  final String image, title;
  final String? subtitle, tag;
  final Object heroTag;
  final VoidCallback onTap;
  const LumiPosterCard({super.key, required this.image, required this.title, this.subtitle,
    this.tag, required this.heroTag, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    return InkWell(onTap: onTap, borderRadius: BorderRadius.circular(LumiDesign.cardRadius),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(aspectRatio: 2 / 3, child: ClipRRect(borderRadius: BorderRadius.circular(LumiDesign.cardRadius),
          child: Stack(fit: StackFit.expand, children: [
            Hero(tag: heroTag, child: Image.network(image, fit: BoxFit.cover, cacheWidth: 320,
              errorBuilder: (_, __, ___) => ColoredBox(color: p.panelElevated, child: Icon(Icons.movie_outlined, color: p.ink3)))),
            if (tag != null && tag!.isNotEmpty) Positioned(left: 6, bottom: 6, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xD9101114), borderRadius: BorderRadius.circular(6)),
              child: Text(tag!, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)))),
          ]))),
        const SizedBox(height: 7),
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
        if (subtitle != null && subtitle!.isNotEmpty) Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: p.ink2, fontSize: 13)),
      ]));
  }
}
