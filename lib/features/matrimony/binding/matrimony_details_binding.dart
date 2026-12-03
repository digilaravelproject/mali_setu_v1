import 'package:get/get.dart';
import '../../../core/network/api_client.dart';
import '../data/data_source/matrimony_data_source.dart';
import '../data/repository/matrimony_repository_impl.dart';
import '../domain/repository/matrimony_repository.dart';
import '../presentation/controller/matrimony_details_controller.dart';

class MatrimonyDetailsBinding extends Bindings {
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
    if (!Get.isRegistered<MatrimonyDetailsController>()) {
      Get.lazyPut(() => MatrimonyDetailsController());
    }
  }
}
