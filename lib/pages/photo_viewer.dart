import 'package:flutter/material.dart';

class PhotoViewer extends StatefulWidget {
  final String url, title;
  final Object? heroTag;
  const PhotoViewer({super.key, required this.url, required this.title, this.heroTag});
  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  final _transform = TransformationController();
  bool _zoomed = false;
  @override
  void initState() { super.initState(); _transform.addListener(_changed); }
  void _changed() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.02;
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }
  @override
  void dispose() { _transform.removeListener(_changed); _transform.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    Widget image = Image.network(widget.url, fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48));
    if (widget.heroTag != null) image = Hero(tag: widget.heroTag!, child: image);
    return Scaffold(backgroundColor: Colors.black, appBar: AppBar(backgroundColor: Colors.black,
      foregroundColor: Colors.white, title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: GestureDetector(onVerticalDragEnd: _zoomed ? null : (d) {
        if ((d.primaryVelocity ?? 0).abs() > 500) Navigator.of(context).pop();
      }, child: Center(child: InteractiveViewer(transformationController: _transform, minScale: 1, maxScale: 4, child: image))));
  }
}
