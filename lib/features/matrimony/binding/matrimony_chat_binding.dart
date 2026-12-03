import 'package:edu_cluezer/core/network/api_client.dart';
import 'package:edu_cluezer/features/matrimony/data/data_source/matrimony_data_source.dart';
import 'package:edu_cluezer/features/matrimony/data/repository/matrimony_repository_impl.dart';
import 'package:edu_cluezer/features/matrimony/domain/repository/matrimony_repository.dart';
import 'package:get/get.dart';
import '../presentation/controller/matrimony_chat_controller.dart';

class MatrimonyChatBinding extends Bindings {
  @override
  void dependencies() {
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
    if (!Get.isRegistered<MatrimonyChatController>()) {
      Get.lazyPut<MatrimonyChatController>(() => MatrimonyChatController());
    }
  }
}
