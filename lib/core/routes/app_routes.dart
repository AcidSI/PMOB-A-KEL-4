import 'package:flutter/material.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/models/item.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/modules/reporting/screens/add_report_screen.dart';
import 'package:find_it/modules/location_discovery/screens/campus_location_picker_screen.dart';
import 'package:find_it/modules/matching_claim/screens/chat_screen.dart';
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
  static const String register = '/register';
  static const String mapDiscovery = '/peta-discovery';
  static const String locationPicker = '/lokasi/pilih';
  static const String profile = '/profil';

  /// Rute yang boleh dibuka tanpa masuk. Rute lain diarahkan ke Masuk.
  static const Set<String> publicRoutes = {splash, onboarding, login, register};

  static bool requiresAuth(String? name) => !publicRoutes.contains(name);

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    // Penjaga sesi: rute yang butuh akun → halaman Masuk.
    if (requiresAuth(settings.name) && !AppSession.isSignedIn) {
      return MaterialPageRoute<void>(
        builder: (_) => const LoginScreen(),
        settings: const RouteSettings(name: login),
      );
    }
    // Sudah masuk → halaman Masuk tidak perlu dibuka lagi.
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
        return _notFound(settings);
      // ------------------------------------------------------- Modul 1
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
          return MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('Item tidak ditemukan')),
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Item dengan id "$arguments" tidak ada pada data aplikasi.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
            settings: settings,
          );
        }
        return _notFound(settings);
      case addReport:
        // Argumen: bool isFound, atau ReportFormArgs (isFound + laporan
        // pasangan untuk mengisi form, dari tombol di halaman Detail).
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
        // Argumen: laporan yang akan diubah (FR-R04).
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
      // ----------------------------------------------------------------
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
