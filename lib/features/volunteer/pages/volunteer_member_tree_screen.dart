import 'dart:math' as math;
import 'package:edu_cluezer/core/constent/api_constants.dart';
import 'package:edu_cluezer/core/network/api_client.dart';
import 'package:edu_cluezer/core/styles/app_colors.dart';
import 'package:edu_cluezer/features/volunteer/data/model/volunteer_profile_model.dart';
import 'package:edu_cluezer/features/volunteer/pages/volunteer_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class VolunteerMemberTreeScreen extends StatefulWidget {
  final int volunteerId;
  final String volunteerName;

  const VolunteerMemberTreeScreen({
    super.key,
    required this.volunteerId,
    required this.volunteerName,
  });

  @override
  State<VolunteerMemberTreeScreen> createState() =>
      _VolunteerMemberTreeScreenState();
}

class _VolunteerMemberTreeScreenState extends State<VolunteerMemberTreeScreen>
    with SingleTickerProviderStateMixin {
  final ApiClient _apiClient = Get.find<ApiClient>();
  late final AnimationController _swingController;
  final TransformationController _transformCtrl = TransformationController();

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _treeData;
  int _totalMembers = 0;

  final Set<String> _collapsedKeys = {};

  @override
  void initState() {
    super.initState();
    _swingController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);
    _fetchTree();
  }

  @override
  void dispose() {
    _transformCtrl.dispose();
    _swingController.dispose();
    super.dispose();
  }

  void _fitTreeToScreen() {
    if (!mounted) return;
    _transformCtrl.value = Matrix4.identity()..scale(0.55);
  }

  void _toggleNode(String key) {
    setState(() {
      if (_collapsedKeys.contains(key)) {
        _collapsedKeys.remove(key);
      } else {
        _collapsedKeys.add(key);
      }
    });
  }

  Future<void> _fetchTree() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final response = await _apiClient.get(
        '${ApiConstants.volunteers}/${widget.volunteerId}/tree',
      );
      final raw = response.data;
      if (raw is Map && raw['data'] is Map) {
        if (!mounted) return;
        setState(() {
          _treeData = Map<String, dynamic>.from(raw['data'] as Map);
          _totalMembers =
              int.tryParse('${raw['total'] ?? _treeData?['total'] ?? 0}') ?? 0;
          _isLoading = false;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) => _fitTreeToScreen());
      } else {
        throw Exception('Invalid tree data');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No volunteers there';
        _isLoading = false;
      });
    }
  }

  VolunteerSearchProfile _mapToVolunteer(Map<String, dynamic> m) {
    final loc = m['location'] is Map
        ? Map<String, dynamic>.from(m['location'] as Map)
        : <String, dynamic>{};

    String? locName(dynamic node) {
      if (node is Map && node['name'] != null) return node['name'].toString();
      if (node is String && node.trim().isNotEmpty) return node.trim();
      return null;
    }

    return VolunteerSearchProfile(
      userId: m['id'] is int ? m['id'] as int : int.tryParse('${m['id']}'),
      user: VolunteerUser(
        id: m['id'] is int ? m['id'] as int : int.tryParse('${m['id']}'),
        name: m['name']?.toString(),
        photo: m['photo']?.toString(),
        designation: m['role']?.toString(),
        state: locName(loc['state']),
        district: locName(loc['district']),
        taluka: locName(loc['taluka']),
        city: locName(loc['city']),
      ),
    );
  }

  Color get _lineColor => AppColors.primary.withValues(alpha: 0.35);

  @override
  Widget build(BuildContext context) {
    final rootMap = _treeData?['root'] is Map
        ? Map<String, dynamic>.from(_treeData!['root'] as Map)
        : <String, dynamic>{};
    final rootLevel = (_treeData?['level'] ?? 'State').toString();
    final rootLevelLabel = rootLevel.isNotEmpty
        ? rootLevel[0].toUpperCase() + rootLevel.substring(1)
        : 'State';

    final rootLoc = rootMap['location'] is Map
        ? rootMap['location'] as Map
        : <String, dynamic>{};
    final stateName = (rootLoc['state'] is Map
            ? rootLoc['state']['name']
            : rootLoc['state'])
        ?.toString();

    final childrenList = (_treeData?['children'] is List)
        ? (_treeData!['children'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];

    final isRootExpanded = !_collapsedKeys.contains('root');

    return Scaffold(
      backgroundColor: const Color(0xFFFFFBFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.black87, size: 20),
          onPressed: () => Get.back(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.volunteerName}\'s Network',
              style: const TextStyle(
                color: Colors.black87,
                fontWeight: FontWeight.bold,
                fontSize: 16.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (!_isLoading)
              Text(
                '$_totalMembers Members in Tree',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Fit All',
            icon: Icon(Icons.fit_screen_rounded, color: AppColors.primary),
            onPressed: _fitTreeToScreen,
          ),
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: AppColors.primary),
            onPressed: _fetchTree,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.groups_outlined,
                          size: 54, color: Colors.grey[400]),
                      const SizedBox(height: 12),
                      Text(_errorMessage!,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey[700],
                          )),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _fetchTree,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : InteractiveViewer(
                  transformationController: _transformCtrl,
                  constrained: false,
                  boundaryMargin: const EdgeInsets.all(300),
                  minScale: 0.15,
                  maxScale: 2.5,
                  child: Padding(
                    padding: const EdgeInsets.all(36),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Root Card
                        Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.bottomCenter,
                          children: [
                            GestureDetector(
                              onTap: () {
                                Get.to(() => VolunteerDetailScreen(
                                    volunteer: _mapToVolunteer(rootMap)));
                              },
                              child: Container(
                                width: 220,
                                padding:
                                    const EdgeInsets.fromLTRB(16, 14, 16, 20),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFFFCE7F3),
                                      Color(0xFFFEF3C7),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppColors.primary
                                        .withValues(alpha: 0.25),
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      rootLevelLabel,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      (rootMap['name'] ?? widget.volunteerName)
                                          .toString(),
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1F2937),
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                    if (stateName != null &&
                                        stateName.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        stateName,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Colors.grey[700],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            if (childrenList.isNotEmpty)
                              Positioned(
                                bottom: -11,
                                child: _buildToggleBadge(
                                  isExpanded: isRootExpanded,
                                  onTap: () => _toggleNode('root'),
                                ),
                              ),
                          ],
                        ),

                        // Children Branches
                        if (childrenList.isNotEmpty && isRootExpanded) ...[
                          _buildVerticalLine(height: 28),
                          _buildBranchRow(
                            List.generate(childrenList.length, (i) {
                              return _buildAreaBranch(
                                  'root', childrenList[i], i);
                            }),
                          ),
                        ] else if (childrenList.isEmpty) ...[
                          const SizedBox(height: 24),
                          Text(
                            'No members under this volunteer yet',
                            style: TextStyle(
                                fontSize: 13, color: Colors.grey[600]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildToggleBadge({
    required bool isExpanded,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.25),
              blurRadius: 4,
            ),
          ],
        ),
        child: Icon(
          isExpanded ? Icons.remove_rounded : Icons.add_rounded,
          size: 14,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildAreaBranch(
      String parentKey, Map<String, dynamic> node, int idx) {
    final level = (node['level'] ?? 'area').toString();
    final levelLabel =
        level.isNotEmpty ? level[0].toUpperCase() + level.substring(1) : 'Area';
    final areaMap = node['area'] is Map ? node['area'] as Map : {};
    final areaName = (areaMap['name'] ?? 'Area').toString();
    final total = int.tryParse('${node['total'] ?? 0}') ?? 0;

    final nodeKey = '$parentKey|$level:$areaName:$idx';
    final isExpanded = !_collapsedKeys.contains(nodeKey);

    final members = (node['members'] is List)
        ? (node['members'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];

    final subChildren = (node['children'] is List)
        ? (node['children'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: AnimatedBuilder(
        animation: _swingController,
        builder: (context, child) {
          final phase = (idx % 2 == 0) ? 1.0 : -1.0;
          final angle =
              math.sin(_swingController.value * math.pi * 2) * 0.025 * phase;
          return Transform.rotate(
            angle: angle,
            alignment: Alignment.topCenter,
            child: child,
          );
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
          _buildVerticalLine(height: 18),
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Container(
                width: 185,
                padding: EdgeInsets.fromLTRB(
                    12, 12, 12, subChildren.isNotEmpty ? 18 : 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.2),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$levelLabel • $total',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      areaName,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1F2937),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (members.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        height: 1,
                        color: Colors.grey.withValues(alpha: 0.18),
                      ),
                      const SizedBox(height: 8),
                      ...members.map((m) {
                        final mName = (m['name'] ?? 'Volunteer').toString();
                        return InkWell(
                          onTap: () {
                            Get.to(() => VolunteerDetailScreen(
                                volunteer: _mapToVolunteer(m)));
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.person_rounded,
                                    size: 14, color: AppColors.primary),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    mName,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xFF374151),
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
              if (subChildren.isNotEmpty)
                Positioned(
                  bottom: -11,
                  child: _buildToggleBadge(
                    isExpanded: isExpanded,
                    onTap: () => _toggleNode(nodeKey),
                  ),
                ),
            ],
          ),
          if (subChildren.isNotEmpty && isExpanded) ...[
            _buildVerticalLine(height: 26),
            _buildBranchRow(
              List.generate(subChildren.length, (i) {
                return _buildAreaBranch(nodeKey, subChildren[i], i);
              }),
            ),
          ],
        ],
      ),
    ),
    );
  }

  Widget _buildVerticalLine({double height = 18}) {
    return Container(
      width: 1.5,
      height: height,
      color: _lineColor,
    );
  }

  Widget _buildBranchRow(List<Widget> children) {
    if (children.length <= 1) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: children,
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: List.generate(children.length, (index) {
        final isFirst = index == 0;
        final isLast = index == children.length - 1;
        return IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 1.5,
                      color: isFirst ? Colors.transparent : _lineColor,
                    ),
                  ),
                  Expanded(
                    child: Container(
                      height: 1.5,
                      color: isLast ? Colors.transparent : _lineColor,
                    ),
                  ),
                ],
              ),
              children[index],
            ],
          ),
        );
      }),
    );
  }
}
