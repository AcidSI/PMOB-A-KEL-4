import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:find_it/modules/reporting/widgets/report_theme.dart';

/// Avatar pengguna: foto profil bila ada, selain itu inisial nama.
/// Dipakai di header Beranda dan kartu identitas Profil.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.initials,
    this.photo,
    this.size = 44,
    this.radius = 14,
    this.fontSize = 16,
  });

  final String initials;
  final Uint8List? photo;
  final double size;
  final double radius;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final photo = this.photo;
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      color: ReportColors.lime,
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          color: const Color(0xFF0A3D24),
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child: photo == null
            ? fallback
            : Image.memory(
                photo,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                // Hemat memori: decode sesuai ukuran tampil.
                cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                    .round(),
                errorBuilder: (context, error, stackTrace) => fallback,
              ),
      ),
    );
  }
}
