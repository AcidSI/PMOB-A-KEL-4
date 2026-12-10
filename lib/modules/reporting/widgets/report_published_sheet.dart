import 'package:flutter/material.dart';

import 'package:find_it/core/models/item.dart';
import 'package:find_it/modules/reporting/widgets/report_components.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';

/// Lembar ringkasan setelah laporan baru terbit: ringkasan laporan, jumlah
/// laporan yang mungkin cocok ([matchCount]), dan langkah berikutnya.
/// Mengembalikan true bila pengguna memilih "Lihat kecocokan".
Future<bool> showReportPublishedSheet(
  BuildContext context, {
  required Item report,
  required int matchCount,
}) async {
  final expiresAt = report.expiresAt;
  final String matchText;
  if (matchCount > 0) {
    matchText = 'Ada $matchCount laporan yang mungkin cocok. Periksa '
        'sekarang.';
  } else if (report.isFound) {
    matchText = 'Belum ada laporan hilang yang cocok. Pemiliknya akan '
        'diberi tahu bila nanti melapor.';
  } else {
    matchText = 'Belum ada temuan yang cocok. Kamu akan diberi tahu bila '
        'ada yang cocok.';
  }
  final nextStep = report.isFound
      ? 'Simpan barangnya dengan baik. Klaim yang masuk bisa ditinjau di '
            'menu Matching.'
      : 'Laporan bisa diubah, diperpanjang, atau ditutup dari Laporan Saya.';

  final result = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: ReportColors.surface,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          key: const Key('report-published-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: ReportColors.green,
              size: 48,
            ),
            const SizedBox(height: 10),
            Text(
              report.isFound ? 'Temuan terbit' : 'Laporan terbit',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: ReportColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${report.nameItem} · ${report.location}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: ReportColors.muted),
            ),
            if (expiresAt != null)
              Text(
                'Berlaku sampai '
                '${Item.formatDateTime(expiresAt).split(' ').first}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: ReportColors.muted,
                ),
              ),
            const SizedBox(height: 16),
            ReportBanner(
              tone: matchCount > 0
                  ? ReportBannerTone.success
                  : ReportBannerTone.info,
              icon: matchCount > 0 ? Icons.link : Icons.notifications_none,
              text: matchText,
            ),
            const SizedBox(height: 10),
            Text(
              nextStep,
              style: const TextStyle(fontSize: 13, color: ReportColors.body),
            ),
            const SizedBox(height: 20),
            if (matchCount > 0) ...[
              FilledButton(
                key: const Key('report-published-matches'),
                onPressed: () => Navigator.pop(sheetContext, true),
                style: FilledButton.styleFrom(
                  backgroundColor: ReportColors.green,
                  minimumSize: const Size.fromHeight(48),
                ),
                child: const Text('Lihat kecocokan'),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton(
              key: const Key('report-published-done'),
              onPressed: () => Navigator.pop(sheetContext, false),
              style: OutlinedButton.styleFrom(
                foregroundColor: ReportColors.green,
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('Selesai'),
            ),
          ],
        ),
      ),
    ),
  );
  return result == true;
}
