import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:edu_cluezer/core/constent/api_constants.dart';
import 'package:edu_cluezer/core/network/api_client.dart';
import 'package:edu_cluezer/core/styles/app_colors.dart';
import 'package:edu_cluezer/features/volunteer/data/model/volunteer_profile_model.dart';
import 'package:edu_cluezer/features/volunteer/pages/volunteer_detail_screen.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class VolunteerDirectoryScreen extends StatefulWidget {
  const VolunteerDirectoryScreen({super.key});

  @override
  State<VolunteerDirectoryScreen> createState() =>
      _VolunteerDirectoryScreenState();
}

class _VolunteerDirectoryScreenState extends State<VolunteerDirectoryScreen> {
  final ApiClient _apiClient = Get.find<ApiClient>();
  final TextEditingController _searchCtrl = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  List<VolunteerSearchProfile> _allVolunteers = [];

  String _stateFilter = '';
  String _districtFilter = '';
  String _talukaFilter = '';
  String _searchQuery = '';
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _fetchVolunteers();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchVolunteers() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final hasFilters = _searchQuery.isNotEmpty ||
          _stateFilter.isNotEmpty ||
          _districtFilter.isNotEmpty ||
          _talukaFilter.isNotEmpty;

      final Map<String, dynamic> queryParams = {};
      if (_searchQuery.isNotEmpty) queryParams['query'] = _searchQuery;
      if (_stateFilter.isNotEmpty) queryParams['state'] = _stateFilter;
      if (_districtFilter.isNotEmpty) queryParams['district'] = _districtFilter;
      if (_talukaFilter.isNotEmpty) queryParams['taluka'] = _talukaFilter;

      final response = await _apiClient.get(
        hasFilters ? ApiConstants.volunteersSearch : ApiConstants.volunteers,
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
      );
      final rawData = response.data;
      debugPrint('VOLUNTEERS_API_RES: $rawData');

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
        _allVolunteers = parsed;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('VOLUNTEERS_API_ERR: $e');
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Failed to load volunteers';
        _isLoading = false;
      });
    }
  }

  List<VolunteerSearchProfile> get _filteredVolunteers {
    return _allVolunteers.where((v) {
      final u = v.user;
      if (_stateFilter.isNotEmpty) {
        final s = (u?.state ?? '').toLowerCase();
        if (!s.contains(_stateFilter.toLowerCase())) return false;
      }
      if (_districtFilter.isNotEmpty) {
        final d = (u?.district ?? '').toLowerCase();
        if (!d.contains(_districtFilter.toLowerCase())) return false;
      }
      if (_talukaFilter.isNotEmpty) {
        final t = ((u?.taluka?.trim().isNotEmpty == true
                    ? u?.taluka
                    : u?.city) ??
                '')
            .toLowerCase();
        if (!t.contains(_talukaFilter.toLowerCase())) return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final name = (u?.name ?? '').toLowerCase();
        final phone = (u?.phone ?? '').toLowerCase();
        final skills = (v.skills ?? '').toLowerCase();
        final city = (u?.city ?? '').toLowerCase();
        final district = (u?.district ?? '').toLowerCase();
        final state = (u?.state ?? '').toLowerCase();
        if (!name.contains(q) &&
            !phone.contains(q) &&
            !skills.contains(q) &&
            !city.contains(q) &&
            !district.contains(q) &&
            !state.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  int get _activeFilterCount {
    int count = 0;
    if (_stateFilter.isNotEmpty) count++;
    if (_districtFilter.isNotEmpty) count++;
    if (_talukaFilter.isNotEmpty) count++;
    return count;
  }

  void _clearFilters() {
    setState(() {
      _stateFilter = '';
      _districtFilter = '';
      _talukaFilter = '';
      _searchCtrl.clear();
      _searchQuery = '';
    });
    _fetchVolunteers();
  }

  void _openFilterBottomSheet() {
    final stateCtrl = TextEditingController(text: _stateFilter);
    final districtCtrl = TextEditingController(text: _districtFilter);
    final talukaCtrl = TextEditingController(text: _talukaFilter);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 12,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Filter by Location',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      stateCtrl.clear();
                      districtCtrl.clear();
                      talukaCtrl.clear();
                    },
                    child: Text(
                      'Reset',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildFilterInput(
                controller: stateCtrl,
                label: 'State',
                hint: 'Type state name (e.g. Maharashtra)',
                icon: Icons.public_rounded,
              ),
              const SizedBox(height: 12),
              _buildFilterInput(
                controller: districtCtrl,
                label: 'District',
                hint: 'Type district name (e.g. Pune)',
                icon: Icons.location_city_rounded,
              ),
              const SizedBox(height: 12),
              _buildFilterInput(
                controller: talukaCtrl,
                label: 'Taluka',
                hint: 'Type taluka name',
                icon: Icons.landscape_rounded,
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: BorderSide(color: Colors.grey.shade300),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          color: Colors.black87,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _stateFilter = stateCtrl.text.trim();
                          _districtFilter = districtCtrl.text.trim();
                          _talukaFilter = talukaCtrl.text.trim();
                        });
                        Navigator.pop(ctx);
                        _fetchVolunteers();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Apply Filters',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFilterInput({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: Colors.grey[400], fontSize: 13.5),
            prefixIcon: Icon(icon, size: 18, color: AppColors.primary),
            filled: true,
            fillColor: Colors.grey[50],
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: AppColors.primary, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredVolunteers;
    final filterCount = _activeFilterCount;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.black87, size: 20),
          onPressed: () => Get.back(),
        ),
        title: const Text(
          'Volunteers',
          style: TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
            fontSize: 19,
          ),
        ),
        actions: [
          if (!_isLoading)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${filtered.length} Active',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (val) {
                            setState(() => _searchQuery = val.trim());
                            _searchDebounce?.cancel();
                            _searchDebounce = Timer(
                              const Duration(milliseconds: 400),
                              _fetchVolunteers,
                            );
                          },
                          decoration: InputDecoration(
                            hintText: 'Search name, skills, city...',
                            hintStyle: TextStyle(
                                color: Colors.grey[500], fontSize: 14),
                            prefixIcon: Icon(CupertinoIcons.search,
                                color: AppColors.primary, size: 20),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close_rounded,
                                        size: 18),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => _searchQuery = '');
                                      _fetchVolunteers();
                                    },
                                  )
                                : null,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 13),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    InkWell(
                      onTap: _openFilterBottomSheet,
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            height: 48,
                            width: 48,
                            decoration: BoxDecoration(
                              color: filterCount > 0
                                  ? AppColors.primary
                                  : const Color(0xFFF3F4F6),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: filterCount > 0
                                    ? AppColors.primary
                                    : Colors.grey.shade200,
                              ),
                            ),
                            child: Icon(
                              Icons.tune_rounded,
                              color: filterCount > 0
                                  ? Colors.white
                                  : Colors.black87,
                              size: 22,
                            ),
                          ),
                          if (filterCount > 0)
                            Positioned(
                              top: -4,
                              right: -4,
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: const BoxDecoration(
                                  color: Colors.orange,
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  '$filterCount',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (filterCount > 0) ...[
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        if (_stateFilter.isNotEmpty)
                          _buildActiveChip('State: $_stateFilter', () {
                            setState(() => _stateFilter = '');
                            _fetchVolunteers();
                          }),
                        if (_districtFilter.isNotEmpty)
                          _buildActiveChip('District: $_districtFilter', () {
                            setState(() => _districtFilter = '');
                            _fetchVolunteers();
                          }),
                        if (_talukaFilter.isNotEmpty)
                          _buildActiveChip('Taluka: $_talukaFilter', () {
                            setState(() => _talukaFilter = '');
                            _fetchVolunteers();
                          }),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _fetchVolunteers,
                    child: _errorMessage != null
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(
                                height:
                                    MediaQuery.of(context).size.height * 0.55,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.error_outline,
                                        size: 48, color: Colors.grey[400]),
                                    const SizedBox(height: 12),
                                    Text(_errorMessage!,
                                        style:
                                            TextStyle(color: Colors.grey[600])),
                                    const SizedBox(height: 12),
                                    ElevatedButton(
                                      onPressed: _fetchVolunteers,
                                      child: const Text('Retry'),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : filtered.isEmpty
                            ? ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                children: [
                                  SizedBox(
                                    height: MediaQuery.of(context).size.height *
                                        0.55,
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.volunteer_activism_outlined,
                                            size: 56, color: Colors.grey[400]),
                                        const SizedBox(height: 12),
                                        Text(
                                          'No volunteers found',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.grey[700],
                                          ),
                                        ),
                                        if (filterCount > 0 ||
                                            _searchQuery.isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          TextButton(
                                            onPressed: _clearFilters,
                                            child: const Text('Reset Filters'),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              )
                            : ListView.separated(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(16),
                                itemCount: filtered.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  return _buildVolunteerCard(filtered[index]);
                                },
                              ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveChip(String label, VoidCallback onRemove) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onRemove,
            child: Icon(Icons.close, size: 14, color: AppColors.primary),
          ),
        ],
      ),
    );
  }

  Widget _buildVolunteerCard(VolunteerSearchProfile volunteer) {
    final user = volunteer.user;
    final name = user?.name ?? 'Volunteer';
    final photo = user?.photo;
    final locationParts = [
      user?.taluka,
      user?.city,
      user?.district,
      user?.state,
    ]
        .where(
            (e) => e != null && e.trim().isNotEmpty && e.toLowerCase() != 'null')
        .map((e) => e!.trim())
        .toSet()
        .toList();
    final locationStr = locationParts.join(', ');

    return InkWell(
      onTap: () {
        Get.to(() => VolunteerDetailScreen(volunteer: volunteer));
      },
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.25),
                  width: 1.5,
                ),
              ),
              child: ClipOval(
                child: Container(
                  width: 56,
                  height: 56,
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
                            size: 28,
                          ),
                        )
                      : Icon(Icons.person_rounded,
                          color: AppColors.primary, size: 28),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (locationStr.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(CupertinoIcons.location_solid,
                            size: 13, color: Colors.grey[500]),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            locationStr,
                            style: TextStyle(
                                fontSize: 12.5, color: Colors.grey[600]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (volunteer.skills != null &&
                      volunteer.skills!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        volunteer.skills!,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.arrow_forward_ios_rounded,
                  size: 13, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }
}
