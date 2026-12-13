import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/data/item_repository.dart';
import 'package:find_it/main.dart';
import 'package:find_it/modules/reporting/domain/report_rules.dart';
import 'package:find_it/core/models/item.dart';
import 'package:find_it/modules/matching_claim/models/match.dart';
import 'package:find_it/modules/reporting/models/report_category.dart';
import 'package:find_it/core/routes/app_routes.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/modules/matching_claim/services/matching_service.dart';
import 'package:find_it/modules/home_discovery/utils/report_search.dart';
import 'package:find_it/modules/home_discovery/widgets/home_bottom_nav.dart';
import 'package:find_it/modules/home_discovery/widgets/home_filter_sheet.dart';
import 'package:find_it/modules/home_discovery/widgets/home_header.dart';
import 'package:find_it/modules/home_discovery/widgets/home_sections.dart';
import 'package:find_it/modules/reporting/widgets/report_components.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';
import 'package:find_it/core/widgets/state_views.dart';

enum ViewStatus { loading, success, error }

/// Beranda Find!t (desain "A · Aksi cepat").
///
/// Susunan: header (sapaan, notifikasi, pencarian) → aksi cepat
/// Hilang/Ditemukan → banner kecocokan (Modul 3) → Laporan saya →
/// filter kategori & jenis → daftar laporan terbaru → navigasi bawah.
///
/// Widget tampilan ada di `lib/widgets/home/`; layar ini hanya berisi
/// state, pengambilan data, dan navigasi.
class HomeScreen extends StatefulWidget {
  final ItemRepository? repository;
  const HomeScreen({super.key, this.repository});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _typeFilters = ['Semua', 'Hilang', 'Ditemukan'];

  late final ItemRepository _repository;
  late final MatchingService _matchingService;
  Timer? _matchingTimer;
  final _searchController = TextEditingController();
  final _reportsSectionKey = GlobalKey();

  ViewStatus _status = ViewStatus.loading;
  List<Item> _items = [];
  String _errorMessage = '';
  String _typeFilter = 'Semua';
  String? _categoryFilter;

  /// Filter lokasi & waktu dari panel filter di kotak pencarian.
  HomeFilters _filters = const HomeFilters();

  final bool _simulateError = false;

  String? get _userId => AppSession.userId;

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
      // Banner kecocokan & badge ikut diperbarui.
      if (mounted) setState(() {});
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
    _searchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- Data

  Future<void> _loadItems() async {
    setState(() => _status = ViewStatus.loading);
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
      setState(() {
        _errorMessage = error.toString().replaceFirst('Exception: ', '');
        _status = ViewStatus.error;
      });
    }
  }

  void _reloadFromRepository() {
    setState(() => _items = _repository.visibleItemsFor(_userId));
  }

  /// Laporan setelah filter jenis, kategori, lokasi, waktu, dan kata kunci.
  ///
  /// Kata kunci dicari lewat [ReportSearch]: setiap kata harus cocok di
  /// salah satu kolom laporan, salah ketik ringan masih ditemukan, dan
  /// hasilnya diurutkan dari yang paling cocok. Tanpa kata kunci, urutan
  /// tetap terbaru dulu.
  List<Item> get _filteredItems {
    final words = ReportSearch.words(_searchController.text);
    final now = DateTime.now();
    final results = <(Item, double, int)>[];
    for (var index = 0; index < _items.length; index++) {
      final item = _items[index];
      final matchesType = switch (_typeFilter) {
        'Hilang' => !item.isFound,
        'Ditemukan' => item.isFound,
        _ => true,
      };
      final matchesCategory =
          _categoryFilter == null ||
          item.category == _categoryFilter ||
          item.category2 == _categoryFilter;
      if (!matchesType || !matchesCategory || !_filters.matches(item, now)) {
        continue;
      }
      final score = ReportSearch.score(item, words);
      if (score != null) results.add((item, score, index));
    }
    if (words.isNotEmpty) {
      // Skor tertinggi dulu; bila sama, urutan asal (terbaru) dipertahankan.
      results.sort((a, b) {
        final byScore = b.$2.compareTo(a.$2);
        return byScore != 0 ? byScore : a.$3.compareTo(b.$3);
      });
    }
    return [for (final result in results) result.$1];
  }

  Future<void> _openFilters() async {
    FocusScope.of(context).unfocus();
    final result = await showHomeFilterSheet(context, _filters);
    if (!mounted || result == null) return;
    setState(() => _filters = result);
  }

  bool get _hasActiveSearch =>
      _searchController.text.trim().isNotEmpty ||
      _categoryFilter != null ||
      _typeFilter != 'Semua' ||
      _filters.activeCount > 0;

  void _clearSearchAndFilters() {
    setState(() {
      _searchController.clear();
      _categoryFilter = null;
      _typeFilter = 'Semua';
      _filters = const HomeFilters();
    });
  }

  /// Laporan milik pengguna untuk kartu ringkas: yang segera berakhir
  /// atau sedang diverifikasi didahulukan.
  List<Item> get _myHighlightedReports {
    final now = DateTime.now();
    int priority(Item item) {
      if (ReportRules.needsExpiryReminder(item, now)) return 0;
      if (item.status == ReportStatus.inVerification) return 1;
      return 2;
    }

    final mine = _repository
        .ownedBy(_userId)
        .where(
          (item) =>
              item.status == ReportStatus.active ||
              item.status == ReportStatus.inVerification,
        )
        .toList();
    mine.sort((a, b) => priority(a).compareTo(priority(b)));
    return mine;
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

  int get _unreadNotifications {
    final userId = _userId;
    final matching = userId == null
        ? 0
        : _matchingService
              .notificationsFor(userId)
              .where((notification) => !notification.isRead)
              .length;
    return matching + AppData.reportNotifications.unread.length;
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
    setState(() {
      _items = _repository.visibleItemsFor(_userId);
      _typeFilter = 'Semua';
      _categoryFilter = null;
      _filters = const HomeFilters();
      _searchController.clear();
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
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Laporan berhasil dipublikasikan.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _openItem(Item item) async {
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

  void _onTabSelected(HomeTab tab) {
    switch (tab) {
      case HomeTab.home:
        break;
      case HomeTab.map:
        Navigator.pushNamed<void>(context, AppRoutes.mapDiscovery);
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          fresh.length == 1
              ? fresh.first.body
              : '${fresh.length} laporan Anda perlu diperhatikan.',
        ),
        action: SnackBarAction(label: 'Lihat', onPressed: _openMyReports),
      ),
    );
  }

  Future<void> _openProfile() async {
    await Navigator.pushNamed<void>(context, AppRoutes.profile);
    // Nama tampilan atau laporan bisa berubah dari halaman Profil.
    if (mounted) _reloadFromRepository();
  }

  // ---------------------------------------------------------------- Teks

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 11) return 'Selamat pagi,';
    if (hour < 15) return 'Selamat siang,';
    if (hour < 18) return 'Selamat sore,';
    return 'Selamat malam,';
  }

  /// Nama & inisial dari sesi (bisa diubah di halaman Profil).
  String get _displayName => AppSession.displayName;
  String get _initials => AppSession.initials;

  static String _relativeTime(Item item) {
    final time = item.createdAt ?? item.eventDate;
    if (time == null) return '';
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    if (diff.inDays == 1) return 'Kemarin';
    if (diff.inDays < 7) return '${diff.inDays} hari lalu';
    return Item.formatDateTime(time).split(' ').first;
  }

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
    final items = _filteredItems;
    final match = _matchSummary;
    final myReports = _myHighlightedReports;

    return RefreshIndicator(
      color: ReportColors.green,
      onRefresh: _loadItems,
      // Satu daftar gulir: header ikut bergulir bersama isi halaman.
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          HomeHeader(
            greeting: _greeting,
            displayName: _displayName,
            initials: _initials,
            unreadCount: _unreadNotifications,
            searchController: _searchController,
            onSearchChanged: (_) => setState(() {}),
            onNotificationsTap: _openMatching,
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
                title: 'Laporan saya',
                actionLabel: 'Kelola',
                onAction: _openMyReports,
              ),
            ),
            const SizedBox(height: 6),
            _padded(HomeMyReportsStrip(reports: myReports, onOpen: _openItem)),
            const SizedBox(height: 20),
          ],
          KeyedSubtree(
            key: _reportsSectionKey,
            child: _padded(const HomeSectionTitle(title: 'Laporan terbaru')),
          ),
          const SizedBox(height: 10),
          // Kategori selebar layar; padding ada di dalam daftar gulirnya.
          HomeCategoryBar(
            categories: [
              for (final category in ReportCategories.all) category.name,
            ],
            selected: _categoryFilter,
            onSelected: (value) => setState(() => _categoryFilter = value),
          ),
          const SizedBox(height: 10),
          _padded(
            HomeTypeSegment(
              options: _typeFilters,
              selected: _typeFilter,
              onChanged: (value) => setState(() => _typeFilter = value),
            ),
          ),
          if (_filters.activeCount > 0) ...[
            const SizedBox(height: 10),
            _padded(_buildActiveFilters()),
          ],
          const SizedBox(height: 14),
          if (items.isEmpty) ...[
            const SizedBox(
              height: 180,
              child: EmptyView(message: 'Tidak ada laporan yang cocok.'),
            ),
            if (_hasActiveSearch)
              Center(
                child: TextButton.icon(
                  key: const Key('home-clear-search'),
                  onPressed: _clearSearchAndFilters,
                  icon: const Icon(Icons.filter_alt_off_outlined),
                  label: const Text('Hapus pencarian & filter'),
                ),
              ),
          ]
          else
            for (final item in items) ...[
              _padded(
                HomeReportCard(
                  item: item,
                  timeLabel: _relativeTime(item),
                  onTap: () => _openItem(item),
                ),
              ),
              const SizedBox(height: 12),
            ],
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
