import 'package:flutter/material.dart';

import '../data/tmdb_service.dart';

class MediaLogoTitle extends StatefulWidget {
  final String tmdbApiKey;
  final String title;
  final String? altTitle;
  final String? fallbackLogoUrl;
  final bool preferMovie;
  final double maxHeight;
  final double maxWidth;
  final TextStyle fallbackStyle;
  final Alignment alignment;
  final int maxLines;

  const MediaLogoTitle({
    super.key,
    required this.tmdbApiKey,
    required this.title,
    this.altTitle,
    this.fallbackLogoUrl,
    this.preferMovie = false,
    this.maxHeight = 42,
    this.maxWidth = 180,
    required this.fallbackStyle,
    this.alignment = Alignment.centerLeft,
    this.maxLines = 2,
  });

  @override
  State<MediaLogoTitle> createState() => _MediaLogoTitleState();
}

class _MediaLogoTitleState extends State<MediaLogoTitle> {
  String? _tmdbLogoUrl;
  bool _tmdbFailed = false;
  bool _fallbackLogoFailed = false;

  @override
  void initState() {
    super.initState();
    _loadLogo();
  }

  @override
  void didUpdateWidget(covariant MediaLogoTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tmdbApiKey != widget.tmdbApiKey ||
        oldWidget.title != widget.title ||
        oldWidget.altTitle != widget.altTitle ||
        oldWidget.fallbackLogoUrl != widget.fallbackLogoUrl ||
        oldWidget.preferMovie != widget.preferMovie) {
      _tmdbLogoUrl = null;
      _tmdbFailed = false;
      _fallbackLogoFailed = false;
      _loadLogo();
    }
  }

  Future<void> _loadLogo() async {
    if (widget.tmdbApiKey.trim().isEmpty || widget.title.trim().isEmpty) return;
    final url = await TmdbService.fetchLogoUrl(
      apiKey: widget.tmdbApiKey,
      title: widget.title,
      altTitle: widget.altTitle,
      preferMovie: widget.preferMovie,
    );
    if (!mounted || url == null || url.isEmpty) return;
    setState(() => _tmdbLogoUrl = url);
  }

  Widget _buildNetworkLogo(String url, VoidCallback onError) {
    return Align(
      alignment: widget.alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: widget.maxHeight,
          maxWidth: widget.maxWidth,
        ),
        child: Image.network(
          url,
          fit: BoxFit.contain,
          alignment: widget.alignment,
          frameBuilder: (ctx, child, frame, wasSync) {
            if (wasSync) return child;
            return AnimatedOpacity(
              opacity: frame == null ? 0.0 : 1.0,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOut,
              child: child,
            );
          },
          errorBuilder: (_, __, ___) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) onError();
            });
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 1. 优先使用 TMDB Logo（用户配置了 Key 且成功获取到时）
    if (_tmdbLogoUrl != null && !_tmdbFailed) {
      return _buildNetworkLogo(_tmdbLogoUrl!, () {
        if (!_tmdbFailed) setState(() => _tmdbFailed = true);
      });
    }

    // 2. 自动回退到 Emby 服务器自带的透明 Logo（无需 TMDB Key 也能显示）
    final embyLogo = widget.fallbackLogoUrl?.trim() ?? '';
    if (embyLogo.isNotEmpty && !_fallbackLogoFailed) {
      return _buildNetworkLogo(embyLogo, () {
        if (!_fallbackLogoFailed) setState(() => _fallbackLogoFailed = true);
      });
    }

    // 3. 均不可用时显示标题文字
    return _fallback();
  }

  Widget _fallback() {
    return Align(
      alignment: widget.alignment,
      child: Text(
        widget.title,
        maxLines: widget.maxLines,
        overflow: TextOverflow.ellipsis,
        style: widget.fallbackStyle,
      ),
    );
  }
}
