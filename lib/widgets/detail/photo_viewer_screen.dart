import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:find_it/core/models/item.dart';

/// Membuka foto laporan di layar penuh. Tidak melakukan apa-apa bila
/// laporan tidak punya foto maupun gambar aset.
Future<void> openPhotoViewer(
  BuildContext context, {
  required Item item,
  int initialIndex = 0,
}) {
  final images = <ImageProvider>[
    for (final bytes in item.photos) MemoryImage(bytes),
    if (item.photos.isEmpty && item.assetPath != null)
      AssetImage(item.assetPath!),
  ];
  if (images.isEmpty) return Future.value();
  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (context, animation, secondaryAnimation) => PhotoViewerScreen(
        images: images,
        initialIndex: initialIndex.clamp(0, images.length - 1),
        title: item.nameItem,
      ),
      transitionsBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

/// Galeri foto layar penuh: geser antarfoto, cubit atau ketuk dua kali
/// untuk memperbesar.
class PhotoViewerScreen extends StatefulWidget {
  const PhotoViewerScreen({
    super.key,
    required this.images,
    this.initialIndex = 0,
    this.title,
  });

  final List<ImageProvider> images;
  final int initialIndex;
  final String? title;

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  static const double _doubleTapScale = 2.5;

  late final PageController _pageController;
  late final List<TransformationController> _transforms;
  late int _index;

  /// Selama foto diperbesar, geser dipakai untuk menggeser foto, bukan
  /// untuk pindah halaman.
  bool _zoomed = false;
  TapDownDetails? _doubleTapDetails;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _pageController = PageController(initialPage: _index);
    _transforms = [
      for (var i = 0; i < widget.images.length; i++) TransformationController(),
    ];
  }

  @override
  void dispose() {
    _pageController.dispose();
    for (final controller in _transforms) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onInteractionEnd(int index) {
    final scale = _transforms[index].value.getMaxScaleOnAxis();
    final zoomed = scale > 1.01;
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  void _onDoubleTap(int index) {
    final controller = _transforms[index];
    if (controller.value.getMaxScaleOnAxis() > 1.01) {
      controller.value = Matrix4.identity();
      setState(() => _zoomed = false);
      return;
    }
    final position = _doubleTapDetails?.localPosition ?? Offset.zero;
    // Perbesar dengan titik yang diketuk tetap di tempatnya.
    controller.value =
        Matrix4.diagonal3Values(_doubleTapScale, _doubleTapScale, 1)
          ..setTranslationRaw(
            -position.dx * (_doubleTapScale - 1),
            -position.dy * (_doubleTapScale - 1),
            0,
          );
    setState(() => _zoomed = true);
  }

  void _onPageChanged(int index) {
    // Foto sebelumnya dikembalikan ke ukuran normal.
    _transforms[_index].value = Matrix4.identity();
    setState(() {
      _index = index;
      _zoomed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.images.length;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            PageView.builder(
              key: const Key('photo-viewer-pages'),
              controller: _pageController,
              physics: _zoomed
                  ? const NeverScrollableScrollPhysics()
                  : const PageScrollPhysics(),
              itemCount: total,
              onPageChanged: _onPageChanged,
              itemBuilder: (_, index) => GestureDetector(
                onDoubleTapDown: (details) => _doubleTapDetails = details,
                onDoubleTap: () => _onDoubleTap(index),
                child: InteractiveViewer(
                  transformationController: _transforms[index],
                  minScale: 1,
                  maxScale: 5,
                  onInteractionEnd: (_) => _onInteractionEnd(index),
                  child: SizedBox.expand(
                    child: Image(
                      image: widget.images[index],
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    IconButton(
                      key: const Key('photo-viewer-close'),
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                    Expanded(
                      child: Text(
                        widget.title ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (total > 1)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          '${_index + 1}/$total',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 24,
              child: IgnorePointer(
                child: Text(
                  'Cubit atau ketuk dua kali untuk memperbesar',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
