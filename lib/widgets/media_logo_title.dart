import 'package:flutter/material.dart';

import '../data/tmdb_service.dart';

class MediaLogoTitle extends StatefulWidget {
  final String tmdbApiKey;
  final String title;
  final String? altTitle;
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
  String? _logoUrl;
  bool _failed = false;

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
        oldWidget.preferMovie != widget.preferMovie) {
      _logoUrl = null;
      _failed = false;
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
    if (!mounted || url == null) return;
    setState(() => _logoUrl = url);
  }

  @override
  Widget build(BuildContext context) {
    if (_logoUrl != null && !_failed) {
      return Align(
        alignment: widget.alignment,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: widget.maxHeight,
            maxWidth: widget.maxWidth,
          ),
          child: Image.network(
            _logoUrl!,
            fit: BoxFit.contain,
            alignment: widget.alignment,
            errorBuilder: (_, __, ___) {
              if (!_failed) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) setState(() => _failed = true);
                });
              }
              return _fallback();
            },
          ),
        ),
      );
    }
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
