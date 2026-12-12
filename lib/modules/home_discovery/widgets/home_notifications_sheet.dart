import 'package:flutter/material.dart';

import 'package:find_it/modules/home_discovery/domain/home_feed.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';

/// Asal notifikasi di pusat notifikasi Beranda.
enum HomeNoticeSource {
  /// Kecocokan & klaim (Modul 3) → buka Matching & Klaim.
  matching,

  /// Masa berlaku / gagal kirim laporan (Modul 1) → buka laporan terkait.
  report,
}

/// Satu baris di pusat notifikasi (gabungan dua sumber).
class HomeNotice {
  const HomeNotice({
    required this.id,
    required this.source,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.isRead,
    this.itemId,
  });

  final String id;
  final HomeNoticeSource source;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool isRead;

  /// Laporan terkait (notifikasi laporan); null = tanpa laporan.
  final String? itemId;
}

/// Pusat notifikasi. Mengembalikan notifikasi yang diketuk (untuk
/// dinavigasikan oleh pemanggil), atau null bila ditutup.
/// [onMarkAllRead] dipanggil saat "Tandai semua dibaca" diketuk.
Future<HomeNotice?> showHomeNotificationsSheet(
  BuildContext context, {
  required List<HomeNotice> notices,
  required VoidCallback onMarkAllRead,
}) {
  return showModalBottomSheet<HomeNotice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: ReportColors.surface,
    builder: (sheetContext) => _NotificationsSheet(
      notices: notices,
      onMarkAllRead: onMarkAllRead,
    ),
  );
}

class _NotificationsSheet extends StatefulWidget {
  const _NotificationsSheet({
    required this.notices,
    required this.onMarkAllRead,
  });

  final List<HomeNotice> notices;
  final VoidCallback onMarkAllRead;

  @override
  State<_NotificationsSheet> createState() => _NotificationsSheetState();
}

class _NotificationsSheetState extends State<_NotificationsSheet> {
  bool _allRead = false;

  bool _isRead(HomeNotice notice) => _allRead || notice.isRead;

  @override
  Widget build(BuildContext context) {
    final notices = widget.notices;
    final unread = notices.where((n) => !_isRead(n)).length;
    final now = DateTime.now();
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      unread == 0
                          ? 'Notifikasi'
                          : 'Notifikasi · $unread belum dibaca',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: ReportColors.ink,
                      ),
                    ),
                  ),
                  if (unread > 0)
                    TextButton(
                      key: const Key('home-notices-read-all'),
                      onPressed: () {
                        widget.onMarkAllRead();
                        setState(() => _allRead = true);
                      },
                      child: const Text('Tandai semua dibaca'),
                    ),
                ],
              ),
            ),
            if (notices.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 24, 24, 40),
                child: Column(
                  children: [
                    Icon(
                      Icons.notifications_none_rounded,
                      size: 48,
                      color: ReportColors.muted,
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Belum ada notifikasi. Kecocokan barang, klaim, dan '
                      'pengingat masa berlaku laporan akan muncul di sini.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: ReportColors.muted),
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 16),
                  itemCount: notices.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, indent: 72),
                  itemBuilder: (context, index) {
                    final notice = notices[index];
                    final read = _isRead(notice);
                    final icon = notice.source == HomeNoticeSource.matching
                        ? Icons.link_rounded
                        : Icons.timer_outlined;
                    return ListTile(
                      key: Key('home-notice-${notice.id}'),
                      tileColor: read ? null : const Color(0xFFF1F8F3),
                      leading: CircleAvatar(
                        backgroundColor: read
                            ? ReportColors.track
                            : const Color(0xFFDDF0E2),
                        foregroundColor: read
                            ? ReportColors.muted
                            : ReportColors.green,
                        child: Icon(icon, size: 20),
                      ),
                      title: Text(
                        notice.title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: read ? FontWeight.w600 : FontWeight.w800,
                          color: ReportColors.ink,
                        ),
                      ),
                      subtitle: Text(
                        '${notice.body}\n'
                        '${HomeFeed.relativeTime(notice.createdAt, now)}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, height: 1.4),
                      ),
                      isThreeLine: true,
                      onTap: () => Navigator.pop(context, notice),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
