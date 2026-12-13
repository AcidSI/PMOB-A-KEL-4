import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/routes/app_routes.dart';
import 'package:find_it/core/widgets/app_snackbar.dart';
import 'package:find_it/firebase_options.dart';
import 'package:find_it/services/local_notification_service.dart';
import 'package:find_it/services/notification_service.dart';

/// Kunci navigator global, dipakai NotificationService untuk berpindah
/// layar ketika notifikasi ditekan.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

final NotificationService notificationService =
    NotificationService(navigatorKey);

final LocalNotificationService localNotificationService =
    LocalNotificationService(navigatorKey);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Didaftarkan sebelum runApp agar pesan yang tiba saat aplikasi
  // tertutup tetap tertangani.
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  await notificationService.init();
  await localNotificationService.init();
  await AppData.init(localNotifications: localNotificationService);

  runApp(const FindItApp());
}

class FindItApp extends StatelessWidget {
  const FindItApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Find!t',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0A5934),
          primary: const Color(0xFF0A5934),
          secondary: const Color(0xFF73C47A),
        ),
        scaffoldBackgroundColor: const Color(0xFFF1F5F9),
        // Semua SnackBar (termasuk modul yang belum memakai AppSnack) tampil
        // putih, berujung bulat, dan mengambang.
        snackBarTheme: AppSnack.theme,
        textTheme: GoogleFonts.poppinsTextTheme(),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF0A5934),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: const Color(0xFF0A5934),
          foregroundColor: Colors.white,
          titleTextStyle: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      initialRoute: AppRoutes.splash,
      onGenerateRoute: AppRoutes.onGenerateRoute,
      onUnknownRoute: AppRoutes.onUnknownRoute,
    );
  }
}
