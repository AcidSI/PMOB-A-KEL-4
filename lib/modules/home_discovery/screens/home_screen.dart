import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:find_it/core/widgets/app_snackbar.dart';
import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/data/item_repository.dart';
import 'package:find_it/main.dart';
import 'package:find_it/core/models/item.dart';
import 'package:find_it/core/routes/app_routes.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/core/widgets/state_views.dart';
import 'package:find_it/modules/home_discovery/domain/home_feed.dart';
import 'package:find_it/modules/home_discovery/widgets/home_bottom_nav.dart';
import 'package:find_it/modules/home_discovery/widgets/home_filter_sheet.dart';
import 'package:find_it/modules/home_discovery/widgets/home_header.dart';
import 'package:find_it/modules/home_discovery/widgets/home_notifications_sheet.dart';
import 'package:find_it/modules/home_discovery/widgets/home_sections.dart';
import 'package:find_it/modules/matching_claim/models/match.dart';
import 'package:find_it/modules/matching_claim/services/matching_service.dart';
import 'package:find_it/modules/reporting/models/report_category.dart';
import 'package:find_it/modules/reporting/widgets/report_components.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';

enum ViewStatus { loading, success, error }

/// Beranda Find!t (desain "A · Aksi cepat").
///
/// Susunan: header (sapaan, notifikasi, pencarian) → aksi cepat
/// Hilang/Ditemukan → banner kecocokan (Modul 3) → Laporan saya →
/// kategori & jenis → daftar laporan terbaru → navigasi bawah.
///
/// Layar ini hanya berisi state, pengambilan data, dan navigasi. Aturan
/// daftar (apa yang tampil, urutan, pencarian) ada di [HomeFeed]; widget
/// tampilan ada di `widgets/`.
class HomeScreen extends StatefulWidget {
  final ItemRepository? repository;
  const HomeScreen({super.key, this.repository});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// Jeda setelah berhenti mengetik sebelum daftar disaring ulang.
  static const _searchDebounce = Duration(milliseconds: 250);

  late final ItemRepository _repository;
  late final MatchingService _matchingService;
  Timer? _matchingTimer;
  Timer? _searchTimer;
  final _searchController = TextEditingController();
  final _reportsSectionKey = GlobalKey();

  ViewStatus _status = ViewStatus.loading;
  List<Item> _items = [];
  String _errorMessage = '';
  bool _refreshing = false;

  /// Teks pencarian yang sudah "diterapkan" (setelah debounce).
  String _appliedSearch = '';
  ReportTypeFilter _type = ReportTypeFilter.all;
  String? _category;

  /// Filter lokasi, waktu, dan laporan selesai dari panel filter.
  HomeFilters _filters = const HomeFilters();

  final bool _simulateError = false;

  String? get _userId => AppSession.userId;

  HomeFeedQuery get _query => HomeFeedQuery(
    text: _appliedSearch,
    type: _type,
    category: _category,
    filters: _filters,
  );

  // ------------------------------------------------------------ Lifecycle

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AppData.repository;
    _matchingService = identical(_repository, AppData.repository)
        ? AppData.matchingService
        : MatchingService(items: _repository.items);
    _matchingTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _matchingService.refreshMatches();
      // Banner & badge diperbarui hanya bila Beranda sedang terlihat.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        setState(() {});
      }
    });
    _repository.changes.addListener(_onRepositoryChanged);
    _loadItems();
  }

  /// Mis. hapus laporan yang diurungkan lewat snackbar.
  void _onRepositoryChanged() {
    if (mounted && _status == ViewStatus.success) _reloadFromRepository();
  }

  @override
  void dispose() {
    _repository.changes.removeListener(_onRepositoryChanged);
    _matchingTimer?.cancel();
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- Data

  /// [silent] = tarik-untuk-muat-ulang: daftar lama tetap tampil, dan bila
  /// gagal cukup snackbar (bukan halaman galat penuh).
  Future<void> _loadItems({bool silent = false}) async {
    if (silent && _status == ViewStatus.success) {
      if (_refreshing) return;
      _refreshing = true;
    } else {
      setState(() => _status = ViewStatus.loading);
    }
    try {
      final items = await _repository.fetchItems(
        simulateError: _simulateError,
        viewerId: _userId,
      );
      if (!mounted) return;
      _matchingService.refreshMatches();
      setState(() {
        _items = [...items];
        _status = ViewStatus.success;
        _errorMessage = '';
      });
      _checkReportReminders();
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      if (silent && _status == ViewStatus.success) {
        _showSnack(message);
      } else {
        setState(() {
          _errorMessage = message;
          _status = ViewStatus.error;
        });
      }
    } finally {
      _refreshing = false;
    }
  }

  void _reloadFromRepository() {
    setState(() => _items = _repository.visibleItemsFor(_userId));
  }

  void _onSearchChanged(String text) {
    _searchTimer?.cancel();
    if (text.trim().isEmpty) {
      // Menghapus pencarian langsung terasa, tanpa jeda.
      setState(() => _appliedSearch = '');
      return;
    }
    _searchTimer = Timer(_searchDebounce, () {
      if (mounted) setState(() => _appliedSearch = text);
    });
  }

  Future<void> _openFilters() async {
    FocusScope.of(context).unfocus();
    final result = await showHomeFilterSheet(context, _filters);
    if (!mounted || result == null) return;
    setState(() => _filters = result);
  }

  void _clearSearchAndFilters() {
    _searchTimer?.cancel();
    FocusScope.of(context).unfocus();
    setState(() {
      _searchController.clear();
      _appliedSearch = '';
      _category = null;
      _type = ReportTypeFilter.all;
      _filters = const HomeFilters();
    });
  }

  /// Kecocokan baru untuk laporan Hilang milik pengguna (Modul 3).
  ({int count, String itemName})? get _matchSummary {
    final userId = _userId;
    if (userId == null) return null;
    final relevant = _matchingService.visibleMatches.where((match) {
      if (match.status == MatchStatus.claimed) return false;
      final lost = _matchingService.itemById(match.lostItemId);
      return lost != null && lost.isOwnedBy(userId);
    }).toList();
    if (relevant.isEmpty) return null;
    final lost = _matchingService.itemById(relevant.first.lostItemId)!;
    return (count: relevant.length, itemName: lost.nameItem);
  }

  // -------------------------------------------------------- Notifikasi

  /// Gabungan notifikasi Matching & Klaim dan pengingat laporan milik
  /// pengguna, terbaru di atas.
  List<HomeNotice> get _notices {
    final userId = _userId;
    if (userId == null) return const [];
    final notices = <HomeNotice>[
      for (final n in _matchingService.notificationsFor(userId))
        HomeNotice(
          id: 'm:${n.id}',
          source: HomeNoticeSource.matching,
          title: n.title,
          body: n.message,
          createdAt: n.createdAt,
          isRead: n.isRead,
        ),
      // Pengingat laporan disimpan global di perangkat; tampilkan hanya
      // yang terkait laporan milik pengguna ini.
      for (final n in AppData.reportNotifications.notices)
        if (n.itemId == null ||
            (_repository.findById(n.itemId!)?.isOwnedBy(userId) ?? false))
          HomeNotice(
            id: 'r:${n.id}',
            source: HomeNoticeSource.report,
            title: n.title,
            body: n.body,
            createdAt: n.createdAt,
            isRead: n.read,
            itemId: n.itemId,
          ),
    ];
    notices.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return notices;
  }

  int get _unreadNotifications => _notices.where((n) => !n.isRead).length;

  void _markNoticeRead(HomeNotice notice) {
    final rawId = notice.id.substring(2);
    switch (notice.source) {
      case HomeNoticeSource.matching:
        _matchingService.markNotificationRead(rawId);
      case HomeNoticeSource.report:
        for (final n in AppData.reportNotifications.notices) {
          if (n.id == rawId) n.read = true;
        }
    }
  }

  Future<void> _openNotifications() async {
    FocusScope.of(context).unfocus();
    final notices = _notices;
    final tapped = await showHomeNotificationsSheet(
      context,
      notices: notices,
      onMarkAllRead: () {
        for (final notice in notices) {
          _markNoticeRead(notice);
        }
      },
    );
    if (!mounted) return;
    setState(() {}); // badge
    if (tapped == null) return;
    _markNoticeRead(tapped);
    setState(() {});
    switch (tapped.source) {
      case HomeNoticeSource.matching:
        await _openMatching();
      case HomeNoticeSource.report:
        final item = tapped.itemId == null
            ? null
            : _repository.findById(tapped.itemId!);
        if (item != null && item.status != ReportStatus.removed) {
          await _openItem(item);
        } else {
          await _openMyReports();
        }
    }
  }

  // ------------------------------------------------------------ Navigasi

  Future<void> _openCreatePicker() async {
    final isFound = await showReportTypePicker(context);
    if (!mounted || isFound == null) return;
    await _createReport(isFound);
  }

  Future<void> _createReport(bool isFound) async {
    final item = await Navigator.pushNamed<Item>(
      context,
      AppRoutes.addReport,
      arguments: isFound,
    );
    if (!mounted || item == null) return;
    // Form Modul 1 sudah menyimpan laporan ke repository & memicu matching.
    // Filter direset agar laporan baru pasti terlihat di daftar.
    _searchTimer?.cancel();
    setState(() {
      _items = _repository.visibleItemsFor(_userId);
      _type = ReportTypeFilter.all;
      _category = null;
      _filters = const HomeFilters();
      _searchController.clear();
      _appliedSearch = '';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final sectionContext = _reportsSectionKey.currentContext;
      if (sectionContext != null && sectionContext.mounted) {
        Scrollable.ensureVisible(
          sectionContext,
          duration: const Duration(milliseconds: 250),
          alignment: 0.1,
        );
      }
    });
    _showSnack('Laporan berhasil dipublikasikan.', type: AppSnackType.success);
  }

  Future<void> _openItem(Item item) async {
    FocusScope.of(context).unfocus();
    // Detail dapat mengubah, menutup, memperpanjang, atau menghapus (soft
    // delete) laporan lewat repository, jadi daftar dimuat ulang.
    await Navigator.pushNamed<String>(
      context,
      AppRoutes.detail,
      arguments: item,
    );
    if (mounted) _reloadFromRepository();
  }

  Future<void> _openMatching() async {
    await Navigator.pushNamed<void>(
      context,
      AppRoutes.matches,
      arguments: _matchingService,
    );
    if (mounted) _reloadFromRepository();
  }

  Future<void> _openMyReports() async {
    await Navigator.pushNamed<void>(context, AppRoutes.myReports);
    if (mounted) _reloadFromRepository();
  }

  Future<void> _openMap() async {
    await Navigator.pushNamed<void>(context, AppRoutes.mapDiscovery);
    if (mounted) _reloadFromRepository();
  }

  Future<void> _openProfile() async {
    await Navigator.pushNamed<void>(context, AppRoutes.profile);
    // Nama, foto profil, atau laporan bisa berubah dari halaman Profil.
    if (mounted) _reloadFromRepository();
  }

  void _onTabSelected(HomeTab tab) {
    switch (tab) {
      case HomeTab.home:
        // Ketuk Beranda saat sudah di Beranda: kembali ke atas.
        final controller = PrimaryScrollController.maybeOf(context);
        if (controller != null && controller.hasClients) {
          controller.animateTo(
            0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      case HomeTab.map:
        _openMap();
      case HomeTab.matching:
        _openMatching();
      case HomeTab.account:
        _openProfile();
    }
  }

  /// FR-R06/FR-R10: pengingat laporan milik pengguna yang hampir/sudah
  /// kedaluwarsa, sekali per laporan.
  void _checkReportReminders() {
    final fresh = AppData.reportNotifications.checkExpiry(
      _repository.ownedBy(_userId),
      _userId,
    );
    if (fresh.isEmpty || !mounted) return;
    AppSnack.show(
      context,
      fresh.length == 1
          ? fresh.first.body
          : '${fresh.length} laporan Anda perlu diperhatikan.',
      type: AppSnackType.warning,
      actionLabel: 'Lihat',
      onAction: _openMyReports,
    );
  }

  void _showSnack(String message, {AppSnackType? type}) =>
      AppSnack.show(context, message, type: type);

  // --------------------------------------------------------------- Build

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ReportColors.background,
      body: switch (_status) {
        ViewStatus.loading => const LoadingView(),
        ViewStatus.error => ErrorView(
          message: _errorMessage,
          onRetry: _loadItems,
        ),
        ViewStatus.success => _buildContent(),
      },
      bottomNavigationBar: HomeBottomNav(
        current: HomeTab.home,
        onTabSelected: _onTabSelected,
        onCreate: _openCreatePicker,
        matchingBadge: _matchSummary?.count ?? 0,
      ),
    );
  }

  Widget _buildContent() {
    final now = DateTime.now();
    final query = _query;
    final items = HomeFeed.build(_items, query, now);
    final match = _matchSummary;
    final myReports = HomeFeed.myHighlights(
      _repository.ownedBy(_userId),
      now,
    );

    return RefreshIndicator(
      color: ReportColors.green,
      onRefresh: () => _loadItems(silent: true),
      // Satu daftar gulir: header ikut bergulir bersama isi halaman.
      // Kartu laporan dibangun malas (SliverList.builder) agar ringan
      // walau laporannya ratusan.
      child: CustomScrollView(
        primary: true,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HomeHeader(
                  greeting: HomeFeed.greeting(now),
                  displayName: AppSession.firstName,
                  initials: AppSession.initials,
                  avatar: AppSession.avatar,
                  onAvatarTap: _openProfile,
                  unreadCount: _unreadNotifications,
                  searchController: _searchController,
                  onSearchChanged: _onSearchChanged,
                  onNotificationsTap: _openNotifications,
                  onFilterTap: _openFilters,
                  activeFilterCount: _filters.activeCount,
                ),
                // Kartu aksi cepat menumpang di lengkungan bawah header.
                HomeHeaderOverlap(child: _buildQuickActions()),
                const SizedBox(height: 16),
                _padded(const _RegistrationCard()),
                const SizedBox(height: 16),
                if (match != null) ...[
                  _padded(
                    HomeMatchBanner(
                      count: match.count,
                      itemName: match.itemName,
                      onTap: _openMatching,
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                if (myReports.isNotEmpty) ...[
                  _padded(
                    HomeSectionTitle(
                      title: myReports.length > 2
                          ? 'Laporan saya · ${myReports.length}'
                          : 'Laporan saya',
                      actionLabel: 'Kelola',
                      onAction: _openMyReports,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _padded(
                    HomeMyReportsStrip(reports: myReports, onOpen: _openItem),
                  ),
                  const SizedBox(height: 20),
                ],
                KeyedSubtree(
                  key: _reportsSectionKey,
                  child: _padded(
                    const HomeSectionTitle(title: 'Laporan terbaru'),
                  ),
                ),
                const SizedBox(height: 10),
                // Kategori selebar layar; padding ada di dalam daftar gulirnya.
                HomeCategoryBar(
                  categories: [
                    for (final category in ReportCategories.all) category.name,
                  ],
                  selected: _category,
                  onSelected: (value) => setState(() => _category = value),
                ),
                const SizedBox(height: 10),
                _padded(
                  HomeTypeSegment(
                    options: ReportTypeFilter.values,
                    selected: _type,
                    onChanged: (value) => setState(() => _type = value),
                  ),
                ),
                if (_filters.activeCount > 0) ...[
                  const SizedBox(height: 10),
                  _padded(_buildActiveFilters()),
                ],
                if (query.isActive && items.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _padded(
                    HomeResultsSummary(
                      count: items.length,
                      query: _appliedSearch,
                      sortedByRelevance: query.hasKeywords,
                      onClear: _clearSearchAndFilters,
                    ),
                  ),
                ] else
                  const SizedBox(height: 14),
              ],
            ),
          ),
          if (items.isEmpty)
            SliverToBoxAdapter(
              child: HomeEmptyState(
                filtered: query.isActive,
                onClear: _clearSearchAndFilters,
                onCreateLost: () => _createReport(false),
                onCreateFound: () => _createReport(true),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.separated(
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final item = items[index];
                  return HomeReportCard(
                    key: ValueKey(item.id),
                    item: item,
                    timeLabel: HomeFeed.relativeTime(
                      item.createdAt ?? item.eventDate,
                      now,
                    ),
                    onTap: () => _openItem(item),
                  );
                },
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  /// Filter panel yang aktif, masing-masing bisa dihapus.
  Widget _buildActiveFilters() {
    final landmark = _filters.landmark;
    final dayLabel = _filters.dayLabel;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (landmark != null)
          InputChip(
            key: const Key('home-active-landmark'),
            avatar: const Icon(Icons.place_outlined, size: 16),
            label: Text(landmark),
            onPressed: _openFilters,
            onDeleted: () =>
                setState(() => _filters = _filters.withoutLandmark()),
          ),
        if (dayLabel != null)
          InputChip(
            key: const Key('home-active-days'),
            avatar: const Icon(Icons.schedule_rounded, size: 16),
            label: Text(dayLabel),
            onPressed: _openFilters,
            onDeleted: () => setState(() => _filters = _filters.withoutDays()),
          ),
        if (_filters.showResolved)
          InputChip(
            key: const Key('home-active-resolved'),
            avatar: const Icon(Icons.task_alt_rounded, size: 16),
            label: const Text('Termasuk yang selesai'),
            onPressed: _openFilters,
            onDeleted: () =>
                setState(() => _filters = _filters.withoutResolved()),
          ),
      ],
    );
  }

  Widget _padded(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: child,
  );

  Widget _buildQuickActions() {
    return Row(
      children: [
        Expanded(
          child: _elevated(
            ReportTypeOption(
              key: const Key('home-create-lost'),
              isFound: false,
              onTap: () => _createReport(false),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _elevated(
            ReportTypeOption(
              key: const Key('home-create-found'),
              isFound: true,
              onTap: () => _createReport(true),
            ),
          ),
        ),
      ],
    );
  }

  /// Bayangan lembut agar kartu terlihat "melayang" di atas header.
  Widget _elevated(Widget child) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ReportRadius.card),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A14282C),
            blurRadius: 22,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Menampilkan status izin dan Firebase Installation ID perangkat.
/// Nilai FID disalin ke Firebase console untuk mengirim notifikasi uji.
class _RegistrationCard extends StatelessWidget {
  const _RegistrationCard();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ReportColors.surface,
        borderRadius: BorderRadius.circular(ReportRadius.card),
        border: Border.all(color: ReportColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Status perangkat',
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<AuthorizationStatus?>(
            valueListenable: notificationService.authorizationStatus,
            builder: (context, status, _) {
              return Text('Izin notifikasi: ${status ?? "belum diketahui"}');
            },
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<String?>(
            valueListenable: notificationService.installationId,
            builder: (context, id, _) {
              if (id == null) {
                return const Row(
                  children: [
                    SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 12),
                    Text('Mendaftarkan perangkat ke FCM...'),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(id, style: textTheme.bodySmall),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: id));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Installation ID berhasil disalin'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy),
                    label: const Text('Salin Installation ID'),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
