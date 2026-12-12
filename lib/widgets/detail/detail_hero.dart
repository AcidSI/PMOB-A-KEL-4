import 'package:flutter/material.dart';

import 'package:find_it/core/models/item.dart';
import 'package:find_it/modules/reporting/widgets/report_components.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';

/// Foto besar di bagian atas halaman Detail.
///
/// Berisi galeri foto (bisa digeser), bayangan tipis di atas agar ikon
/// status bar & tombol tetap terbaca di foto terang, tombol kembali/peta,
/// dan penanda "1/3" bila foto lebih dari satu.
class DetailHero extends StatelessWidget {
  const DetailHero({
    super.key,
    required this.item,
    required this.height,
    required this.photoIndex,
    required this.onPhotoChanged,
    required this.onBack,
    this.onOpenMap,
    this.onOpenPhoto,
  });

  final Item item;

  /// Tinggi area foto (belum termasuk tinggi status bar).
  final double height;
  final int photoIndex;
  final ValueChanged<int> onPhotoChanged;
  final VoidCallback onBack;

  /// Null = laporan tanpa koordinat, tombol peta disembunyikan.
  final VoidCallback? onOpenMap;

  /// Dipanggil saat foto diketuk, dengan indeks foto yang sedang tampil.
  /// Null = foto tidak bisa dibuka layar penuh.
  final ValueChanged<int>? onOpenPhoto;

  bool get _hasImage => item.photos.isNotEmpty || item.assetPath != null;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final photoCount = item.photos.length;

    return SizedBox(
      height: height + topInset,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _DetailPhotos(
            item: item,
            onPhotoChanged: onPhotoChanged,
            onTap: onOpenPhoto == null ? null : () => onOpenPhoto!(photoIndex),
          ),
          // Bayangan atas: menjaga ikon status bar & tombol tetap kontras.
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 140,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x66000000), Color(0x00000000)],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            top: topInset + 12,
            child: ReportIconButton(
              icon: Icons.arrow_back,
              tooltip: 'Kembali',
              filled: true,
              onPressed: onBack,
            ),
          ),
          if (onOpenMap != null)
            Positioned(
              right: 16,
              top: topInset + 12,
              child: ReportIconButton(
                key: const Key('detail-open-map'),
                icon: Icons.map_outlined,
                tooltip: 'Lihat di peta kampus',
                filled: true,
                onPressed: onOpenMap!,
              ),
            ),
          if (photoCount > 1 || (onOpenPhoto != null && _hasImage))
            Positioned(
              right: 16,
              // Di atas lengkung kartu putih yang menumpuk foto.
              bottom: 44,
              child: IgnorePointer(
                child: _PhotoCounter(index: photoIndex, total: photoCount),
              ),
            ),
        ],
      ),
    );
  }
}

/// Foto laporan dalam satu kotak berujung bulat (bukan selebar layar).
///
/// Persegi, selebar konten tapi paling besar [maxSize] agar tidak raksasa
/// di layar lebar (web/tablet). Bisa digeser bila foto lebih dari satu,
/// diketuk untuk dibuka layar penuh, dengan penanda "1/3" dan titik halaman.
class DetailPhotoBox extends StatelessWidget {
  const DetailPhotoBox({
    super.key,
    required this.item,
    required this.photoIndex,
    required this.onPhotoChanged,
    this.onOpenPhoto,
    this.maxSize = 360,
    this.radius = 24,
  });

  final Item item;
  final int photoIndex;
  final ValueChanged<int> onPhotoChanged;

  /// Dipanggil saat foto diketuk; null = tidak bisa diperbesar.
  final ValueChanged<int>? onOpenPhoto;
  final double maxSize;
  final double radius;

  bool get _hasImage => item.photos.isNotEmpty || item.assetPath != null;

  @override
  Widget build(BuildContext context) {
    final photoCount = item.photos.length;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxSize),
        child: AspectRatio(
          aspectRatio: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: ReportColors.line),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1414282C),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _DetailPhotos(
                    item: item,
                    onPhotoChanged: onPhotoChanged,
                    onTap: onOpenPhoto == null
                        ? null
                        : () => onOpenPhoto!(photoIndex),
                  ),
                  if (photoCount > 1 || (onOpenPhoto != null && _hasImage))
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: IgnorePointer(
                        child: _PhotoCounter(
                          index: photoIndex,
                          total: photoCount,
                        ),
                      ),
                    ),
                  if (photoCount > 1)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 16,
                      child: IgnorePointer(
                        child: _PageDots(
                          index: photoIndex,
                          total: photoCount,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.index, required this.total});
  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < total; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == index ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == index ? Colors.white : const Color(0x99FFFFFF),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}

class _DetailPhotos extends StatelessWidget {
  const _DetailPhotos({
    required this.item,
    required this.onPhotoChanged,
    this.onTap,
  });

  final Item item;
  final ValueChanged<int> onPhotoChanged;
  final VoidCallback? onTap;

  Widget _tappable(Widget child) => onTap == null
      ? child
      : GestureDetector(
          key: const Key('detail-photo-open'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: child,
        );

  @override
  Widget build(BuildContext context) {
    if (item.photos.isNotEmpty) {
      return PageView.builder(
        key: const Key('detail-photos'),
        itemCount: item.photos.length,
        onPageChanged: onPhotoChanged,
        itemBuilder: (_, index) => _tappable(
          Image.memory(item.photos[index], fit: BoxFit.cover),
        ),
      );
    }
    if (item.assetPath case final asset?) {
      return _tappable(Image.asset(asset, fit: BoxFit.cover));
    }
    return ColoredBox(
      color: ReportColors.typeTint(item.isFound),
      child: Center(
        child: Icon(
          ReportArtwork.iconFor(item.category),
          size: 110,
          color: ReportColors.typeColor(item.isFound),
        ),
      ),
    );
  }
}

class _PhotoCounter extends StatelessWidget {
  const _PhotoCounter({required this.index, required this.total});
  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0x99000000),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            total > 1 ? Icons.photo_library_outlined : Icons.zoom_out_map,
            size: 14,
            color: Colors.white,
          ),
          const SizedBox(width: 6),
          Text(
            // Satu foto: penanda bahwa foto bisa diketuk untuk diperbesar.
            total > 1 ? '${index + 1}/$total' : 'Perbesar',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
