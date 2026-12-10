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
