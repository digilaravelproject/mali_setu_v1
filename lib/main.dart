import 'dart:io';
import 'package:edu_cluezer/core/routes/app_routes.dart';
import 'package:edu_cluezer/core/styles/theme/app_light_theme.dart';
import 'package:edu_cluezer/core/styles/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'core/constent/app_constants.dart';
import 'core/localization/languages.dart';
import 'core/localization/language_controller.dart';
import 'core/helper/local_notification_helper.dart';
import 'core/widgets/whatsapp_support_fab.dart';
import 'core/services/notification_handler_service.dart';
import 'features/_init/binding/init_binding.dart';
import 'features/_init/presentation/page/splash_page.dart';
import 'init_app.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  print("════════════════════════════════════════════════════════════");
  print("📩 [FCM BACKGROUND NOTIFICATION RECEIVED]");
  print("   Message ID: ${message.messageId}");
  print("   Title:      ${message.notification?.title}");
  print("   Body:       ${message.notification?.body}");
  print("   Data:       ${message.data}");
  print("════════════════════════════════════════════════════════════");

  // If this is a data-only notification payload (no automatic system tray display by FCM),
  // show the rich local notification with expandable big picture image!
  if (message.notification == null) {
    try {
      await NotificationHandlerService.showBackgroundNotification(message);
    } catch (e) {
      print("❌ [BackgroundHandler] Error showing notification: $e");
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Custom global fallback for any unhandled widget build errors (prevents red screen / grey screen)
  ErrorWidget.builder = (FlutterErrorDetails details) {
    debugPrint("⚠️ [Global ErrorWidget] Caught unhandled build error: ${details.exception}");
    return Material(
      color: Colors.white,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.08),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.error_outline_rounded,
                    size: 48,
                    color: Colors.redAccent,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  "Something went wrong",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "Please try again or return to the home screen.",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () {
                    Get.offAllNamed(AppRoutes.dashboard);
                  },
                  icon: const Icon(Icons.home_rounded),
                  label: const Text("Go to Home"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  };

  await initApp();
  await LocalNotificationHelper.init();
  
  // Register background notification handler on Android
  if (Platform.isAndroid) {
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  }
  
  // Initialize LanguageController
  Get.put(LanguageController());

  runApp(MyApp());
}

final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
GlobalKey<ScaffoldMessengerState>();

class MyApp extends StatelessWidget {

  const MyApp({super.key,});

  @override
  Widget build(BuildContext context) {
    // Get the LanguageController to use saved locale
    final languageController = Get.find<LanguageController>();
    
    /// without screen capture protector
    return GetMaterialApp(
        debugShowCheckedModeBanner: false,
        title: AppConstants.appName,
        translations: Languages(),
        locale: languageController.currentLocale.value,
        fallbackLocale: const Locale('en', 'US'),
        theme: AppLightTheme.lightTheme,
        darkTheme: AppLightTheme.lightTheme,
        // darkTheme: AppDarkTheme.darkTheme,
        scaffoldMessengerKey: rootScaffoldMessengerKey,
        getPages: AppPages.getPages,
        initialRoute: AppRoutes.splash,
        onGenerateInitialRoutes: (String initialRouteName) {
          return [
            GetPageRoute(
              page: () => const SplashPage(),
              binding: InitBinding(),
              routeName: AppRoutes.splash,
            ),
          ];
        },
        navigatorObservers: [
          WhatsAppSupportFab.routeObserver,
        ],
        routingCallback: (routing) {
          WhatsAppSupportFab.refresh();
        },
        builder: (context, child) {
          final mediaQuery = MediaQuery.of(context);
          return MediaQuery(
            data: mediaQuery.copyWith(
              textScaler: mediaQuery.textScaler.clamp(
                minScaleFactor: 0.85,
                maxScaleFactor: 1.15,
              ),
            ),
            child: child ?? const SizedBox.shrink(),
          );
        },
    );


    /// with screen capture protector
   /* return ScreenCaptureProtector(
      child: GetMaterialApp(
      debugShowCheckedModeBanner: false,
      title: AppConstants.appName,
      translations: Languages(),
      locale: languageController.currentLocale.value,
      fallbackLocale: const Locale('en', 'US'),
      theme: AppLightTheme.lightTheme,
      darkTheme: AppLightTheme.lightTheme,
      // darkTheme: AppDarkTheme.darkTheme,
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      getPages: AppPages.getPages,
      initialRoute: AppRoutes.splash,
      ),
    );*/
  }
}
