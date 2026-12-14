import 'package:flutter/material.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/models/item.dart';
import 'package:find_it/core/services/api_client.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/modules/reporting/screens/add_report_screen.dart';
import 'package:find_it/modules/location_discovery/screens/campus_location_picker_screen.dart';
import 'package:find_it/modules/matching_claim/screens/chat_screen.dart';
import 'package:find_it/modules/matching_claim/screens/claim_screens.dart';
import 'package:find_it/modules/home_discovery/screens/detail_screen.dart';
import 'package:find_it/modules/home_discovery/screens/home_screen.dart';
import 'package:find_it/modules/auth_profile/screens/login_screen.dart';
import 'package:find_it/modules/location_discovery/screens/map_discovery_screen.dart';
import 'package:find_it/modules/matching_claim/screens/matching_screen.dart';
import 'package:find_it/modules/reporting/screens/my_reports_screen.dart';
import 'package:find_it/core/screens/not_found_screen.dart';
import 'package:find_it/modules/auth_profile/screens/onboarding_screen.dart';
import 'package:find_it/modules/auth_profile/screens/profile_screen.dart';
import 'package:find_it/modules/auth_profile/screens/register_screen.dart';
import 'package:find_it/modules/auth_profile/screens/splash_screen.dart';
import 'package:find_it/modules/matching_claim/services/matching_service.dart';

class AppRoutes {
  AppRoutes._();

  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String home = '/home';
  static const String detail = '/detail';
  static const String addReport = '/laporan/tambah';
  static const String editReport = '/laporan/ubah';
  static const String myReports = '/laporan/saya';
  static const String chat = '/chat';
  static const String chatHistory = '/chat/riwayat';
  static const String matches = '/matching';
  static const String matchDetail = '/matching/detail';
  static const String claimDetail = '/klaim/detail';
  static const String register = '/register';
  static const String mapDiscovery = '/peta-discovery';
  static const String locationPicker = '/lokasi/pilih';
  static const String profile = '/profil';

  static const Set<String> publicRoutes = {splash, onboarding, login, register};

  static bool requiresAuth(String? name) => !publicRoutes.contains(name);

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    if (requiresAuth(settings.name) && !AppSession.isSignedIn) {
      return MaterialPageRoute<void>(
        builder: (_) => const LoginScreen(),
        settings: const RouteSettings(name: login),
      );
    }
    if (settings.name == login && AppSession.isSignedIn) {
      return MaterialPageRoute<void>(
        builder: (_) => const HomeScreen(),
        settings: const RouteSettings(name: home),
      );
    }
    switch (settings.name) {
      case splash:
        return MaterialPageRoute<void>(
          builder: (_) => const SplashScreen(),
          settings: settings,
        );
      case onboarding:
        return MaterialPageRoute<void>(
          builder: (_) => const OnboardingScreen(),
          settings: settings,
        );
      case login:
        return MaterialPageRoute<void>(
          builder: (_) => const LoginScreen(),
          settings: settings,
        );
      case home:
        return MaterialPageRoute<void>(
          builder: (_) => const HomeScreen(),
          settings: settings,
        );
      case register:
        return MaterialPageRoute<String>(
          builder: (_) => const RegisterScreen(),
          settings: settings,
        );
      case matches:
        final arguments = settings.arguments;
        if (arguments is MatchingService) {
          return MaterialPageRoute<void>(
            builder: (_) => MatchingScreen(service: arguments),
            settings: settings,
          );
        }
        return MaterialPageRoute<void>(
          builder: (_) => MatchingScreen(service: AppData.matchingService),
          settings: settings,
        );
      case matchDetail:
        final arguments = settings.arguments;
        if (arguments is String && arguments.isNotEmpty) {
          return MaterialPageRoute<void>(
            builder: (_) => MatchDetailScreen(
              service: AppData.matchingService,
              matchId: arguments,
            ),
            settings: settings,
          );
        }
        if (arguments is ({MatchingService service, String matchId})) {
          return MaterialPageRoute<void>(
            builder: (_) => MatchDetailScreen(
              service: arguments.service,
              matchId: arguments.matchId,
            ),
            settings: settings,
          );
        }
        return _notFound(settings);
      case claimDetail:
        final arguments = settings.arguments;
        if (arguments is String && arguments.isNotEmpty) {
          return MaterialPageRoute<void>(
            builder: (_) => ClaimReviewScreen(
              service: AppData.matchingService,
              claimId: arguments,
            ),
            settings: settings,
          );
        }
        if (arguments is ({MatchingService service, String claimId})) {
          return MaterialPageRoute<void>(
            builder: (_) => ClaimReviewScreen(
              service: arguments.service,
              claimId: arguments.claimId,
            ),
            settings: settings,
          );
        }
        return _notFound(settings);
      case detail:
        final arguments = settings.arguments;
        if (arguments is Item) {
          return MaterialPageRoute<String>(
            builder: (_) => DetailScreen(item: arguments),
            settings: settings,
          );
        }
        if (arguments is String) {
          final item = AppData.repository.findById(arguments);
          if (item != null) {
            return MaterialPageRoute<String>(
              builder: (_) => DetailScreen(item: item),
              settings: settings,
            );
          }
          return MaterialPageRoute<String>(
            builder: (_) => _RemoteItemDetailLoader(itemId: arguments),
            settings: settings,
          );
        }
        return _notFound(settings);
      case addReport:
        final arguments = settings.arguments;
        if (arguments is bool) {
          return MaterialPageRoute<Item>(
            builder: (_) => AddReportScreen(isFound: arguments),
            settings: settings,
          );
        }
        if (arguments is ReportFormArgs) {
          return MaterialPageRoute<Item>(
            builder: (_) => AddReportScreen(
              isFound: arguments.isFound,
              prefillFrom: arguments.prefillFrom,
            ),
            settings: settings,
          );
        }
        return _notFound(settings);
      case editReport:
        final arguments = settings.arguments;
        if (arguments is Item) {
          return MaterialPageRoute<Item>(
            builder: (_) => AddReportScreen(
              isFound: arguments.isFound,
              editItem: arguments,
            ),
            settings: settings,
          );
        }
        return _notFound(settings);
      case myReports:
        return MaterialPageRoute<void>(
          builder: (_) => const MyReportsScreen(),
          settings: settings,
        );
      case profile:
        return MaterialPageRoute<void>(
          builder: (_) => const ProfileScreen(),
          settings: settings,
        );
      case chatHistory:
        return MaterialPageRoute<void>(
          builder: (_) => const ChatHistoryScreen(),
          settings: settings,
        );
      case chat:
        final arguments = settings.arguments;
        if (arguments is String) {
          return MaterialPageRoute<void>(
            builder: (_) => ChatScreen(
              service: AppData.matchingService,
              claimId: arguments,
            ),
            settings: settings,
          );
        }
        if (arguments is ({MatchingService service, String claimId})) {
          return MaterialPageRoute<void>(
            builder: (_) => ChatScreen(
              service: arguments.service,
              claimId: arguments.claimId,
            ),
            settings: settings,
          );
        }
        return _notFound(settings);
      case mapDiscovery:
        final arguments = settings.arguments;
        return MaterialPageRoute<void>(
          builder: (_) => arguments is Item
              ? MapDiscoveryScreen(initialSelectedItem: arguments)
              : const MapDiscoveryScreen(),
          settings: settings,
        );
      case locationPicker:
        final arguments = settings.arguments;
        if (arguments is Map<String, dynamic>) {
          return MaterialPageRoute<CampusLocationResult>(
            builder: (_) => CampusLocationPickerScreen(
              initialCenter: arguments['initialCenter'],
              initialLocationName: arguments['initialLocationName'],
            ),
            settings: settings,
          );
        }
        return MaterialPageRoute<CampusLocationResult>(
          builder: (_) => const CampusLocationPickerScreen(),
          settings: settings,
        );
      default:
        return null;
    }
  }

  static Route<dynamic> onUnknownRoute(RouteSettings settings) =>
      _notFound(settings);

  static Route<dynamic> _notFound(RouteSettings settings) {
    return MaterialPageRoute<void>(
      builder: (_) => NotFoundScreen(routeName: settings.name),
      settings: settings,
    );
  }
}

class _RemoteItemDetailLoader extends StatefulWidget {
  const _RemoteItemDetailLoader({required this.itemId});

  final String itemId;

  @override
  State<_RemoteItemDetailLoader> createState() =>
      _RemoteItemDetailLoaderState();
}

class _RemoteItemDetailLoaderState extends State<_RemoteItemDetailLoader> {
  bool _loading = true;
  Item? _item;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    Item? found = AppData.repository.findById(widget.itemId);
    if (found == null && ApiClient.instance.isConfigured) {
      try {
        await AppData.repository.fetchItems(viewerId: AppSession.userId);
        found = AppData.repository.findById(widget.itemId);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _item = found;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_item != null) {
      return DetailScreen(item: _item!);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Laporan tidak ditemukan')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Laporan dengan ID "${widget.itemId}" tidak tersedia atau sudah ditutup.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
