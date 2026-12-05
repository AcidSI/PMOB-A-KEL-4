import 'package:flutter/material.dart';

import 'package:find_it/core/models/item.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';

/// Potongan tampilan halaman Detail laporan. Tanpa state; data & aksi
/// diberikan oleh `DetailScreen`.

// ============================================================ Format

/// Format tanggal ramah baca, mis. "11 Okt 2026" atau "11 Okt 2026 · 14.00".
class DetailFormat {
  DetailFormat._();

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  static String date(DateTime d) =>
      '${d.day} ${_months[d.month - 1]} ${d.year}';

  static String time(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}.'
      '${d.minute.toString().padLeft(2, '0')}';

  /// Jam 00.00 dianggap "jam tidak diketahui" (data lama hanya menyimpan
  /// tanggal), jadi cukup tanggalnya saja.
  static bool _hasTime(DateTime d) => d.hour != 0 || d.minute != 0;

  static String dateTime(DateTime d) =>
      _hasTime(d) ? '${date(d)} · ${time(d)}' : date(d);

  /// Waktu kejadian, termasuk rentang ("11 Okt 2026 · 09.00–11.00").
  static String event(DateTime? start, DateTime? end) {
    if (start == null) return 'Belum dicantumkan';
    if (end == null) return dateTime(start);
    final sameDay =
        start.year == end.year &&
        start.month == end.month &&
        start.day == end.day;
    if (sameDay) return '${date(start)} · ${time(start)}–${time(end)}';
    return '${dateTime(start)} – ${dateTime(end)}';
  }
}

// ======================================================== Judul bagian

class DetailSectionTitle extends StatelessWidget {
  const DetailSectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: ReportColors.ink,
        ),
      ),
    );
  }
}

// ======================================================= Kartu info

/// Satu baris informasi barang (ikon · label · nilai).
typedef DetailInfoRow = ({IconData icon, String label, String value});

/// Kartu info bergaris. Panjang daftar bebas, tidak ada kotak "yatim"
/// seperti pada grid 2 kolom.
class DetailInfoCard extends StatelessWidget {
  const DetailInfoCard({super.key, required this.rows, this.onOpenMap});

  final List<DetailInfoRow> rows;

  /// Bila diisi, baris pertama (Lokasi) mendapat tombol "Peta".
  final VoidCallback? onOpenMap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: ReportColors.surfaceSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ReportColors.line),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                indent: 62,
                color: ReportColors.line,
              ),
            _InfoRow(
              row: rows[i],
              action: i == 0 && onOpenMap != null
                  ? TextButton(
                      onPressed: onOpenMap,
                      style: TextButton.styleFrom(
                        foregroundColor: ReportColors.green,
                        visualDensity: VisualDensity.compact,
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Text('Peta'),
                    )
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.row, this.action});
  final DetailInfoRow row;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFE1F3E5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(row.icon, size: 18, color: ReportColors.green),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: ReportColors.muted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  row.value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: ReportColors.ink,
                  ),
                ),
              ],
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

// ===================================================== Kartu pelapor

class DetailReporterCard extends StatelessWidget {
  const DetailReporterCard({
    super.key,
    required this.name,
    required this.lines,
    this.isOwner = false,
  });

  final String name;

  /// Baris kecil di bawah nama (tanggal lapor, riwayat ubah, masa berlaku).
  final List<String> lines;
  final bool isOwner;

  String get _initials {
    final words = name.split(' ').where((w) => w.isNotEmpty);
    final letters = words.take(2).map((w) => w[0]).join().toUpperCase();
    return letters.isEmpty ? '?' : letters;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('detail-meta'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ReportColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: ReportColors.lime,
              borderRadius: BorderRadius.circular(14),
            ),
            child: isOwner
                ? const Icon(Icons.person, color: Color(0xFF0A3D24))
                : Text(
                    _initials,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0A3D24),
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: ReportColors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Tooltip(
                      message: 'Sivitas Unand terverifikasi',
                      child: Icon(
                        Icons.verified_rounded,
                        size: 16,
                        color: ReportColors.green,
                      ),
                    ),
                  ],
                ),
                for (final line in lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      line,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: ReportColors.muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ================================================ Kartu detail rahasia

/// Detail pembeda; hanya dirender untuk pemilik laporan.
class DetailSecretCard extends StatelessWidget {
  const DetailSecretCard({super.key, required this.secret});
  final String secret;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('secret-detail-card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ReportColors.greenDeep,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lock_outline, size: 16, color: ReportColors.limeText),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Detail pembeda · hanya kamu yang melihat',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: ReportColors.onDeepMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            secret,
            style: const TextStyle(
              fontSize: 14,
              height: 1.5,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

// ==================================================== Tombol pemilik

/// Tombol aksi pemilik dengan tinggi seragam.
class DetailActionButton extends StatelessWidget {
  const DetailActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.filled = false,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool filled;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    );
    const textStyle = TextStyle(fontWeight: FontWeight.w700);
    if (filled) {
      return FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: ReportColors.green,
          minimumSize: const Size.fromHeight(50),
          shape: shape,
          textStyle: textStyle,
        ),
      );
    }
    final color = danger ? ReportColors.lost : ReportColors.ink;
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        minimumSize: const Size.fromHeight(50),
        side: BorderSide(
          color: danger
              ? ReportColors.lost.withValues(alpha: 0.5)
              : ReportColors.outline,
          width: 1.5,
        ),
        shape: shape,
        textStyle: textStyle,
      ),
    );
  }
}

/// Teks deskripsi barang; kosong → keterangan abu-abu.
class DetailDescription extends StatelessWidget {
  const DetailDescription(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final empty = text.trim().isEmpty;
    return Text(
      empty ? 'Pelapor tidak menambahkan deskripsi.' : text.trim(),
      style: TextStyle(
        fontSize: 14,
        height: 1.6,
        color: empty ? ReportColors.muted : ReportColors.body,
        fontStyle: empty ? FontStyle.italic : FontStyle.normal,
      ),
    );
  }
}

/// Label sederhana untuk jenis penyimpanan barang (nilai enum).
String detailKeepingLabel(Item item) =>
    item.keepingNote ?? item.keeping?.label ?? '';

// ===================================================== Bilah aksi bawah

/// Aksi utama di bawah halaman Detail (ajukan klaim, lapor temuan, dll).
typedef DetailCta = ({
  Key key,
  String label,
  IconData icon,
  String? hint,
  VoidCallback? onPressed,
});

class DetailActionBar extends StatelessWidget {
  const DetailActionBar({super.key, required this.cta});
  final DetailCta cta;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
        decoration: const BoxDecoration(
          color: ReportColors.surface,
          border: Border(top: BorderSide(color: ReportColors.line)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (cta.hint case final hint?) ...[
              Text(
                hint,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: ReportColors.muted,
                ),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton.icon(
              key: cta.key,
              onPressed: cta.onPressed,
              icon: Icon(cta.icon, size: 20),
              label: Text(cta.label),
              style: FilledButton.styleFrom(
                backgroundColor: ReportColors.green,
                disabledBackgroundColor: ReportColors.track,
                disabledForegroundColor: ReportColors.muted,
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(ReportRadius.button),
                ),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
