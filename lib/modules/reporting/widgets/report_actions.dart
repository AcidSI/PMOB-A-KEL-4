import 'dart:async';

import 'package:flutter/material.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/data/item_repository.dart';
import 'package:find_it/modules/reporting/domain/report_rules.dart';
import 'package:find_it/core/models/item.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';

/// Hasil aksi pemilik atas laporan.
sealed class ReportActionResult {
  const ReportActionResult();
}

/// Laporan berubah (diperpanjang/ditutup).
class ReportUpdated extends ReportActionResult {
  final Item item;
  const ReportUpdated(this.item);
}

/// Laporan dihapus (soft delete).
class ReportDeleted extends ReportActionResult {
  const ReportDeleted();
}

/// Aksi pemilik (perpanjang, tutup, hapus) beserta dialog konfirmasinya.
/// Dipakai oleh layar Detail dan Laporan Saya agar perilakunya sama.
/// Setiap aksi yang berhasil memicu ulang matching Modul 3.
class ReportActions {
  ReportActions({ItemRepository? repository})
    : _repository = repository ?? AppData.repository;

  final ItemRepository _repository;

  String? get _userId => AppSession.userId;

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  ReportActionResult? _run(
    BuildContext context,
    ReportActionResult Function() action,
    String successMessage,
  ) {
    try {
      final result = action();
      AppData.matchingService.refreshMatches();
      _snack(context, successMessage);
      return result;
    } on StateError catch (error) {
      _snack(context, error.message);
      return null;
    }
  }

  /// FR-R10: perpanjang 90 hari.
  ReportActionResult? extend(BuildContext context, Item item) {
    return _run(
      context,
      () => ReportUpdated(_repository.extend(item.id, userId: _userId)),
      'Masa berlaku diperpanjang '
      '${ReportRules.expiryDaysFor(isFound: item.isFound)} hari.',
    );
  }

  /// Tutup laporan dengan alasan (barang ketemu sendiri, dll.).
  /// Alasan "dititipkan" bukan penutupan: barang masih menunggu pemiliknya,
  /// jadi laporan tetap aktif dan hanya keberadaannya yang diperbarui.
  static const _handedToPost = 'Barang saya titipkan ke pos satpam / TU';

  Future<ReportActionResult?> close(BuildContext context, Item item) async {
    final reasons = item.isFound
        ? [
            'Barang sudah dikembalikan langsung ke pemiliknya',
            if (item.status == ReportStatus.active &&
                item.keeping != ItemKeeping.atSecurityPost)
              _handedToPost,
            'Lainnya',
          ]
        : const [
            'Barang sudah saya temukan sendiri',
            'Tidak lagi mencari barang ini',
            'Lainnya',
          ];
    final reason = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: ReportColors.surface,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Tutup laporan',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Laporan ditandai selesai dan tidak tampil di pencarian '
                'maupun pencocokan. Pilih alasannya:',
                style: TextStyle(fontSize: 13, color: ReportColors.muted),
              ),
              const SizedBox(height: 12),
              for (final option in reasons)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(sheetContext, option),
                    style: OutlinedButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      foregroundColor: ReportColors.ink,
                      minimumSize: const Size.fromHeight(50),
                      side: const BorderSide(color: ReportColors.outline),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(option),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (reason == null || !context.mounted) return null;
    if (reason == _handedToPost) return _markHandedToPost(context, item);
    var finalReason = reason;
    if (reason == 'Lainnya') {
      final other = await _askOtherReason(context);
      if (other == null || !context.mounted) return null;
      finalReason = other;
    }
    return _run(
      context,
      () => ReportUpdated(
        _repository.close(item.id, userId: _userId, reason: finalReason),
      ),
      'Laporan ditutup.',
    );
  }

  /// Alasan bebas saat pengguna memilih "Lainnya".
  /// Perbarui keberadaan barang menjadi "dititipkan" tanpa menutup laporan.
  Future<ReportActionResult?> _markHandedToPost(
    BuildContext context,
    Item item,
  ) async {
    final place = await _askText(
      context,
      title: 'Dititipkan di mana?',
      hint: 'mis. Pos satpam Gedung F',
      confirmLabel: 'Simpan',
      maxLength: ReportRules.maxKeepingNoteLength,
      validator: (v) => ReportRules.validateKeepingNote(v, required: true),
    );
    if (place == null || !context.mounted) return null;
    return _run(
      context,
      () => ReportUpdated(
        _repository.update(
          item.copyWith(
            keeping: ItemKeeping.atSecurityPost,
            keepingNote: place,
          ),
        ),
      ),
      'Keberadaan barang diperbarui. Laporan tetap aktif agar pemiliknya '
          'bisa menemukan dan mengklaim.',
    );
  }

  /// Dialog isian satu baris dengan validasi.
  Future<String?> _askText(
    BuildContext context, {
    required String title,
    required String hint,
    required String confirmLabel,
    required int maxLength,
    required String? Function(String?) validator,
  }) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final error = controller.text.isEmpty
              ? null
              : validator(controller.text);
          return AlertDialog(
            title: Text(title),
            content: TextField(
              controller: controller,
              autofocus: true,
              maxLength: maxLength,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setDialogState(() {}),
              decoration: InputDecoration(hintText: hint, errorText: error),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: validator(controller.text) != null
                    ? null
                    : () => Navigator.pop(
                        dialogContext,
                        controller.text.trim(),
                      ),
                child: Text(confirmLabel),
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
    return result;
  }

  Future<String?> _askOtherReason(BuildContext context) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final text = controller.text.trim();
          return AlertDialog(
            title: const Text('Alasan menutup laporan'),
            content: TextField(
              key: const Key('close-other-reason'),
              controller: controller,
              autofocus: true,
              maxLength: 100,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setDialogState(() {}),
              decoration: const InputDecoration(
                hintText: 'mis. Barang ternyata dipinjam teman',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: text.length < 3
                    ? null
                    : () => Navigator.pop(dialogContext, text),
                child: const Text('Tutup laporan'),
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
    return result;
  }

  /// FR-R05: hapus (soft delete) setelah konfirmasi.
  Future<ReportActionResult?> delete(BuildContext context, Item item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus laporan?'),
        content: const Text(
          'Laporan disembunyikan dari semua pengguna dan tidak ikut '
          'pencocokan lagi. Jika barang sudah ketemu, sebaiknya pilih '
          '"Tutup laporan" agar riwayatnya tetap ada.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ReportColors.lost),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return null;
    final previousStatus = item.status;
    try {
      _repository.softDelete(item.id, userId: _userId);
    } on StateError catch (error) {
      _snack(context, error.message);
      return null;
    }
    AppData.matchingService.refreshMatches();
    // Snackbar ada di ScaffoldMessenger aplikasi, jadi tetap tampil walau
    // layar Detail sudah ditutup. Daftar yang terbuka memuat ulang lewat
    // [ItemRepository.changes].
    const undoWindow = Duration(seconds: 6);
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final snackBar = messenger.showSnackBar(
        SnackBar(
          content: const Text('Laporan dihapus.'),
          behavior: SnackBarBehavior.floating,
          duration: undoWindow,
          action: SnackBarAction(
            label: 'Urungkan',
            onPressed: () {
              try {
                _repository.restore(
                  item.id,
                  userId: _userId,
                  previousStatus: previousStatus,
                );
                AppData.matchingService.refreshMatches();
              } on StateError {
                // Laporan sudah berubah di tempat lain; abaikan.
              }
            },
          ),
        ),
      );
    // Flutter terbaru tidak menutup sendiri snackbar yang punya tombol aksi,
    // jadi ditutup manual setelah [undoWindow] — hanya bila masih tampil,
    // agar tidak menutup snackbar lain yang muncul sesudahnya.
    var isClosed = false;
    snackBar.closed.then((_) => isClosed = true);
    Timer(undoWindow, () {
      if (!isClosed) snackBar.close();
    });
    return const ReportDeleted();
  }
}
