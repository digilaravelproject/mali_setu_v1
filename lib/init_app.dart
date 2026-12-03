import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:firebase_core/firebase_core.dart';
import 'core/network/api_client.dart';
import 'core/storage/shared_prefs.dart';
import 'features/Auth/service/auth_service.dart';
import 'core/services/deep_link_service.dart';
import 'core/services/notification_handler_service.dart';
import 'features/matrimony/data/data_source/matrimony_data_source.dart';
import 'features/matrimony/data/repository/matrimony_repository_impl.dart';
import 'features/matrimony/domain/repository/matrimony_repository.dart';


Future<void> initApp() async {
  if (Platform.isIOS) {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: 'AIzaSyBbGRlQRbCQS85FjCeptZ2VmKJg502HYGw',
        appId: '1:58378864066:ios:a3044996b8f5ba8b73c25b',
        messagingSenderId: '58378864066',
        projectId: 'malisetu-be0df',
        storageBucket: 'malisetu-be0df.firebasestorage.app',
        iosBundleId: 'com.malisetu.app',
      ),
    );
  } else {
    await Firebase.initializeApp();
  }

  // Initialize SharedPreferences
  await SharedPrefs.init();

  // Set preferred orientations
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Set system UI overlay style for transparent status bar
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  // Initialize ApiClient as a singleton in GetX
  Get.put(ApiClient(), permanent: true);

  // Initialize AuthService as a permanent singleton
  Get.put(AuthService(), permanent: true);

  // Initialize DeepLinkService
  Get.put(await DeepLinkService().init(), permanent: true);

  // Initialize NotificationHandlerService for Push and Deep Navigation
  Get.put(await NotificationHandlerService().init(), permanent: true);

  // Global Matrimony dependencies (ensures cold-start notification deep-links never fail)
  if (!Get.isRegistered<MatrimonyDataSource>()) {
    Get.lazyPut<MatrimonyDataSource>(
      () => MatrimonyDataSourceImpl(apiClient: Get.find<ApiClient>()),
      fenix: true,
    );
  }
  if (!Get.isRegistered<MatrimonyRepository>()) {
    Get.lazyPut<MatrimonyRepository>(
      () => MatrimonyRepositoryImpl(dataSource: Get.find<MatrimonyDataSource>()),
      fenix: true,
    );
  }
}
