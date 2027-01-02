import 'package:edu_cluezer/core/constent/api_constants.dart';
import 'package:edu_cluezer/features/matrimony/data/model/connection_requests_response.dart';
import 'package:edu_cluezer/features/matrimony/presentation/controller/matrimony_requests_controller.dart';
import 'package:edu_cluezer/core/routes/app_routes.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../widgets/custom_image_view.dart';
import '../../../../core/widgets/whatsapp_support_fab.dart';

class MatrimonyRequestsScreen extends GetWidget<MatrimonyRequestsController> {
  const MatrimonyRequestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).primaryColor;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        floatingActionButton: const WhatsAppSupportFab(bottomPadding: 16),
        appBar: AppBar(
          title: Text(
            "connection_requests".tr,
            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black, fontSize: 18),
          ),
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black, size: 20),
            onPressed: () => Get.back(),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(58),
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE5E7EB), width: 0.8),
              ),
              child: TabBar(
                dividerColor: Colors.transparent,
                dividerHeight: 0,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: 4,
                      offset: const Offset(0, 1.5),
                    ),
                  ],
                ),
                labelColor: primaryColor,
                unselectedLabelColor: const Color(0xFF6B7280),
                labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13.5),
                tabs: [
                  Obx(() {
                    final count = controller.receivedRequests.length;
                    final text = count > 0 ? "${'received'.tr} ($count)" : 'received'.tr;
                    return Tab(
                      height: 38,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.call_received_rounded, size: 16),
                          const SizedBox(width: 6),
                          Text(text),
                        ],
                      ),
                    );
                  }),
                  Obx(() {
                    final count = controller.sentRequests.length;
                    final text = count > 0 ? "${'sent'.tr} ($count)" : 'sent'.tr;
                    return Tab(
                      height: 38,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.call_made_rounded, size: 16),
                          const SizedBox(width: 6),
                          Text(text),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
        body: TabBarView(
          children: [
            _buildReceivedList(),
            _buildSentList(),
          ],
        ),
      ),
    );
  }

  Widget _buildReceivedList() {
    return Obx(() {
      if (controller.isLoading.value && controller.receivedRequests.isEmpty) {
        return _buildLoading();
      }
      return RefreshIndicator(
        onRefresh: controller.fetchRequests,
        color: Get.theme.primaryColor,
        child: controller.receivedRequests.isEmpty
            ? _buildEmptyState("no_received_requests".tr)
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: controller.receivedRequests.length,
                itemBuilder: (context, index) {
                  return _buildRequestCard(controller.receivedRequests[index], isSent: false);
                },
              ),
      );
    });
  }

  Widget _buildSentList() {
    return Obx(() {
      if (controller.isLoading.value && controller.sentRequests.isEmpty) {
        return _buildLoading();
      }
      return RefreshIndicator(
        onRefresh: controller.fetchRequests,
        color: Get.theme.primaryColor,
        child: controller.sentRequests.isEmpty
            ? _buildEmptyState("no_sent_requests".tr)
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: controller.sentRequests.length,
                itemBuilder: (context, index) {
                  return _buildRequestCard(controller.sentRequests[index], isSent: true);
                },
              ),
      );
    });
  }

  Widget _buildRequestCard(ConnectionRequest request, {required bool isSent}) {
    final user = isSent ? request.receiver : request.sender;
    final name = user?.name ?? "Anonymous";
    final age = user?.age?.toString() ?? "-";
    final profession = user?.occupation ?? "Professional";
    final location = user?.city ?? user?.state ?? "Unknown";
    final status = request.status?.capitalizeFirst ?? "Pending";
    
    Color statusColor = Colors.orange;
    if (status.toLowerCase() == "accepted") statusColor = Colors.green;
    if (status.toLowerCase() == "rejected") statusColor = Colors.red;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () {
              final targetId = user?.id;
              if (targetId != null) {
                Get.toNamed(
                  AppRoutes.matrimonyProfileScreen,
                  arguments: {'id': targetId},
                );
              }
            },
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
              children: [
                Container(
                  width: 70,
                  height: 70,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(35),
                    child: user?.profileImage != null && user!.profileImage!.isNotEmpty
                        ? CustomImageView(
                            url: ApiConstants.imageBaseUrl + user.profileImage!,
                            fit: BoxFit.cover,
                            placeHolder: (context, url) => Container(
                              decoration: BoxDecoration(
                                color: Colors.purple.withOpacity(0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.person, color: Colors.purple, size: 35),
                            ),
                            errorWidget: (context, url, error) => Container(
                              decoration: BoxDecoration(
                                color: Colors.purple.withOpacity(0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.person, color: Colors.purple, size: 35),
                            ),
                          )
                        : Container(
                            decoration: BoxDecoration(
                              color: Colors.purple.withOpacity(0.1),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.person, color: Colors.purple, size: 35),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusColor.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(status, style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text("$age yrs • $profession", style: TextStyle(color: Colors.grey[600], fontSize: 13)),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.location_on, size: 14, color: Colors.grey[400]),
                          const SizedBox(width: 2),
                          Expanded(child: Text(location, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.grey[400], fontSize: 12))),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ),
          ),
          if (request.message != null && request.message!.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              margin: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                "\"${request.message}\"",
                style: TextStyle(color: Colors.grey[700], fontStyle: FontStyle.italic, fontSize: 13),
              ),
            ),
          const SizedBox(height: 12),
          if (!isSent && status.toLowerCase() == "pending")
             Padding(
               padding: const EdgeInsets.only(left: 12, right: 12, bottom: 12),
               child: Obx(() => Row(
                 children: [
                   Expanded(
                     child: OutlinedButton(
                       onPressed: controller.isLoading.value 
                           ? null 
                           : () => controller.respondToRequest(request.id!, "rejected"),
                       style: OutlinedButton.styleFrom(
                         foregroundColor: Colors.red,
                         side: const BorderSide(color: Colors.red, width: 1.5),
                         padding: const EdgeInsets.symmetric(vertical: 12),
                         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                       ),
                        child: const Text("Decline", style: TextStyle(fontWeight: FontWeight.bold)),
                     ),
                   ),
                   const SizedBox(width: 12),
                   Expanded(
                     child: ElevatedButton(
                       onPressed: controller.isLoading.value 
                           ? null 
                           : () => controller.respondToRequest(request.id!, "accepted"),
                       style: ElevatedButton.styleFrom(
                         backgroundColor: Colors.green,
                         foregroundColor: Colors.white,
                         elevation: 0,
                         padding: const EdgeInsets.symmetric(vertical: 12),
                         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                       ),
                        child: const Text("Accept", style: TextStyle(fontWeight: FontWeight.bold)),
                     ),
                   ),
                 ],
               )),
             )
          else
            const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _buildLoading() {
    return Center(
      child: CircularProgressIndicator(color: Get.theme.primaryColor),
    );
  }

  Widget _buildEmptyState(String message) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Container(
          height: constraints.maxHeight,
          alignment: Alignment.center,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.people_outline, size: 80, color: Colors.grey[300]),
              const SizedBox(height: 16),
              Text(message, style: TextStyle(color: Colors.grey[500], fontSize: 16)),
            ],
          ),
        ),
      ),
    );
  }
}
