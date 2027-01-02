import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:edu_cluezer/core/constent/api_constants.dart';
import 'package:edu_cluezer/core/network/api_client.dart';
import 'package:edu_cluezer/core/styles/app_colors.dart';
import 'package:edu_cluezer/features/volunteer/data/model/volunteer_profile_model.dart';
import 'package:edu_cluezer/features/volunteer/pages/volunteer_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class VolunteerTreeScreen extends StatefulWidget {
  const VolunteerTreeScreen({super.key});

  @override
  State<VolunteerTreeScreen> createState() => _VolunteerTreeScreenState();
}

class _VolunteerTreeScreenState extends State<VolunteerTreeScreen>
    with SingleTickerProviderStateMixin {
  final ApiClient _apiClient = Get.find<ApiClient>();
  late final AnimationController _swingController;
  final TransformationController _transformCtrl = TransformationController();

  bool _isLoading = true;
  String? _errorMessage;
  List<VolunteerSearchProfile> _volunteers = [];
  double _currentScale = 0.42;

  // Track expanded state for tree nodes
  final Set<String> _collapsedKeys = {};

  @override
  void initState() {
    super.initState();
    _swingController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);
    _transformCtrl.addListener(_onTransformChanged);
    _fetchVolunteers();
  }

  void _onTransformChanged() {
    final scale = _transformCtrl.value.getMaxScaleOnAxis();
    if ((scale - _currentScale).abs() > 0.03) {
      setState(() => _currentScale = scale);
    }
  }

  @override
  void dispose() {
    _transformCtrl.removeListener(_onTransformChanged);
    _transformCtrl.dispose();
    _swingController.dispose();
    super.dispose();
  }

  void _fitTreeToScreen() {
    if (!mounted) return;
    _transformCtrl.value = Matrix4.identity()..scale(0.42);
  }

  Future<void> _fetchVolunteers() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final response = await _apiClient.get(ApiConstants.volunteers);
      final rawData = response.data;
      List<dynamic> list = [];
      if (rawData is Map) {
        final dataField = rawData['data'];
        if (dataField is Map && dataField['data'] is List) {
          list = dataField['data'] as List;
        } else if (dataField is List) {
          list = dataField;
        }
      }

      final parsed = list.whereType<Map>().map((item) {
        final m = Map<String, dynamic>.from(item);
        final vp = m['volunteer_profile'] is Map
            ? Map<String, dynamic>.from(m['volunteer_profile'] as Map)
            : <String, dynamic>{};
        final loc = m['location'] is Map
            ? Map<String, dynamic>.from(m['location'] as Map)
            : <String, dynamic>{};

        String? locName(dynamic node) {
          if (node is Map && node['name'] != null) {
            return node['name'].toString();
          }
          if (node is String && node.trim().isNotEmpty) {
            return node.trim();
          }
          return null;
        }

        return VolunteerSearchProfile(
          id: vp['id'] is int ? vp['id'] as int : int.tryParse('${vp['id']}'),
          userId: m['id'] is int ? m['id'] as int : int.tryParse('${m['id']}'),
          skills: vp['skills']?.toString(),
          experience: vp['experience']?.toString(),
          availability: vp['availability']?.toString(),
          location: vp['location']?.toString(),
          bio: vp['bio']?.toString(),
          status: (m['status'] ?? vp['status'])?.toString(),
          user: VolunteerUser(
            id: m['id'] is int ? m['id'] as int : int.tryParse('${m['id']}'),
            name: m['name']?.toString(),
            email: m['email']?.toString(),
            phone: m['phone']?.toString(),
            photo: m['photo']?.toString(),
            status: m['status']?.toString(),
            reffralCode: m['referral_code']?.toString(),
            occupation: m['occupation']?.toString(),
            designation: m['designation']?.toString(),
            state: locName(loc['state']),
            district: locName(loc['district']),
            taluka: locName(loc['taluka']),
            city: locName(loc['city']),
          ),
        );
      }).toList();

      if (!mounted) return;
      setState(() {
        _volunteers = parsed;
        _isLoading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitTreeToScreen());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Failed to load volunteer tree';
        _isLoading = false;
      });
    }
  }

  /// Build person-at-every-level hierarchy:
  /// State Lead (Person) -> City Leads (Persons) -> Taluka/District Members (Persons)
  Widget _buildPersonTree(List<VolunteerSearchProfile> volunteers) {
    // Group by State
    final byState = <String, List<VolunteerSearchProfile>>{};
    for (final v in volunteers) {
      final s = (v.user?.state?.trim().isNotEmpty == true)
          ? v.user!.state!.trim()
          : 'Other State';
      byState.putIfAbsent(s, () => []).add(v);
    }

    return _buildBranchRow(
      byState.entries.map((stateEntry) {
        final stateName = stateEntry.key;
        final stateList = stateEntry.value;
        // First person in state acts as State Level Lead, rest grouped by City
        final stateLead = stateList.first;
        final remainingAfterState = stateList.skip(1).toList();

        final byCity = <String, List<VolunteerSearchProfile>>{};
        for (final v in remainingAfterState) {
          final c = (v.user?.city?.trim().isNotEmpty == true)
              ? v.user!.city!.trim()
              : ((v.user?.district?.trim().isNotEmpty == true)
                  ? v.user!.district!.trim()
                  : 'City');
          byCity.putIfAbsent(c, () => []).add(v);
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildVerticalLine(height: 16),
              _buildHangingPersonNode(
                stateLead,
                0,
                levelLabel: 'State: $stateName',
                levelColor: const Color(0xFF2563EB),
              ),
              if (byCity.isNotEmpty) ...[
                _buildVerticalLine(height: 18),
                _buildBranchRow(
                  byCity.entries.map((cityEntry) {
                    final cityName = cityEntry.key;
                    final cityList = cityEntry.value;
                    final cityLead = cityList.first;
                    final talukaMembers = cityList.skip(1).toList();

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildVerticalLine(height: 14),
                          _buildHangingPersonNode(
                            cityLead,
                            1,
                            levelLabel: 'City: $cityName',
                            levelColor: const Color(0xFF7C3AED),
                          ),
                          if (talukaMembers.isNotEmpty) ...[
                            _buildVerticalLine(height: 16),
                            _buildBranchRow(
                              List.generate(talukaMembers.length, (idx) {
                                final m = talukaMembers[idx];
                                final tName = (m.user?.taluka?.trim().isNotEmpty ==
                                        true)
                                    ? m.user!.taluka!.trim()
                                    : ((m.user?.district?.trim().isNotEmpty ==
                                            true)
                                        ? m.user!.district!.trim()
                                        : 'Taluka');
                                return Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  child: _buildHangingPersonNode(
                                    m,
                                    idx + 2,
                                    levelLabel: 'Taluka: $tName',
                                    levelColor: const Color(0xFF059669),
                                  ),
                                );
                              }),
                            ),
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.black87, size: 20),
          onPressed: () => Get.back(),
        ),
        title: const Text(
          'Volunteer Tree',
          style: TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Fit All',
            icon: Icon(Icons.fit_screen_rounded, color: AppColors.primary),
            onPressed: _fitTreeToScreen,
          ),
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: AppColors.primary),
            onPressed: _fetchVolunteers,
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
                      Icon(Icons.error_outline,
                          size: 48, color: Colors.grey[400]),
                      const SizedBox(height: 12),
                      Text(_errorMessage!,
                          style: TextStyle(color: Colors.grey[600])),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _fetchVolunteers,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : _volunteers.isEmpty
                  ? const Center(child: Text('No volunteers found'))
                  : Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          color: AppColors.primary.withValues(alpha: 0.08),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.touch_app_rounded,
                                  size: 15, color: AppColors.primary),
                              const SizedBox(width: 6),
                              Text(
                                'Drag & pinch to explore • Tap any volunteer for details',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: InteractiveViewer(
                            transformationController: _transformCtrl,
                            constrained: false,
                            boundaryMargin: const EdgeInsets.all(300),
                            minScale: 0.15,
                            maxScale: 2.5,
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  // Root Node
                                  _buildRootBadge(),
                                  _buildVerticalLine(height: 24),
                                  // Person-at-every-level Tree
                                  _buildPersonTree(_volunteers),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
    );
  }

  Widget _buildRootBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary,
            AppColors.primary.withValues(alpha: 0.8),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.account_tree_rounded, color: Colors.white, size: 20),
          const SizedBox(width: 8),
          Text(
            'Mali Setu Volunteers (${_volunteers.length})',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildHangingPersonNode(
    VolunteerSearchProfile volunteer,
    int index, {
    String? levelLabel,
    Color? levelColor,
  }) {
    final user = volunteer.user;
    final photo = user?.photo;
    final name = user?.name ?? 'Volunteer';
    final role = levelLabel ??
        (user?.designation?.isNotEmpty == true
            ? user!.designation!
            : (user?.occupation ?? 'Volunteer'));
    final badgeColor = levelColor ?? AppColors.primary;
    final isBlueprintMode = _currentScale < 0.65;

    if (isBlueprintMode) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 2,
            height: 16,
            color: badgeColor.withValues(alpha: 0.5),
          ),
          GestureDetector(
            onTap: () {
              Get.to(() => VolunteerDetailScreen(volunteer: volunteer));
            },
            child: Container(
              width: 106,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: badgeColor.withValues(alpha: 0.6), width: 1.5),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: badgeColor,
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'V',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    role,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: badgeColor,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return AnimatedBuilder(
      animation: _swingController,
      builder: (context, child) {
        final phase = (index % 2 == 0) ? 1.0 : -1.0;
        final angle = math.sin(_swingController.value * math.pi * 2) *
            0.035 *
            phase;
        return Transform.rotate(
          angle: angle,
          alignment: Alignment.topCenter,
          child: child,
        );
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 2,
            height: 22,
            color: AppColors.primary.withValues(alpha: 0.45),
          ),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
          ),
          GestureDetector(
            onTap: () {
              Get.to(() => VolunteerDetailScreen(volunteer: volunteer));
            },
            child: Container(
              width: 132,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.3), width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.4),
                          width: 1.5),
                    ),
                    child: ClipOval(
                      child: Container(
                        width: 48,
                        height: 48,
                        color: AppColors.primary.withValues(alpha: 0.08),
                        child: (photo != null && photo.isNotEmpty)
                            ? CachedNetworkImage(
                                imageUrl: photo.startsWith('http')
                                    ? photo
                                    : '${ApiConstants.imageBaseUrl}$photo',
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) => Icon(
                                  Icons.person_rounded,
                                  color: AppColors.primary,
                                  size: 26,
                                ),
                              )
                            : Icon(Icons.person_rounded,
                                color: AppColors.primary, size: 26),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    role,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.primary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerticalLine({double height = 16}) {
    return Container(
      width: 2,
      height: height,
      color: Colors.grey.shade400,
    );
  }

  /// Connects sibling branches with a continuous horizontal bar at the top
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
                      height: 2,
                      color: isFirst ? Colors.transparent : Colors.grey.shade400,
                    ),
                  ),
                  Expanded(
                    child: Container(
                      height: 2,
                      color: isLast ? Colors.transparent : Colors.grey.shade400,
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
