import 'package:cached_network_image/cached_network_image.dart';
import 'package:edu_cluezer/core/constent/api_constants.dart';
import 'package:edu_cluezer/core/network/api_client.dart';
import 'package:edu_cluezer/core/styles/app_colors.dart';
import 'package:edu_cluezer/features/volunteer/data/model/volunteer_profile_model.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

class VolunteerDetailScreen extends StatefulWidget {
  final VolunteerSearchProfile volunteer;

  const VolunteerDetailScreen({super.key, required this.volunteer});

  @override
  State<VolunteerDetailScreen> createState() => _VolunteerDetailScreenState();
}

class _VolunteerDetailScreenState extends State<VolunteerDetailScreen> {
  final ApiClient _apiClient = Get.find<ApiClient>();

  late VolunteerSearchProfile _volunteer;
  bool _isLoadingTeam = false;
  int _totalReferrals = 0;
  int _activeReferrals = 0;
  List<dynamic> _teamMembers = [];

  @override
  void initState() {
    super.initState();
    _volunteer = widget.volunteer;
    _fetchVolunteerById();
    _fetchTeamStats();
  }

  Future<void> _fetchVolunteerById() async {
    final userId = _volunteer.userId ?? _volunteer.user?.id;
    if (userId == null) return;

    try {
      final response = await _apiClient.get('${ApiConstants.volunteers}/$userId');
      final rawData = response.data;
      if (rawData is Map && rawData['data'] is Map) {
        final m = Map<String, dynamic>.from(rawData['data'] as Map);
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

        final updated = VolunteerSearchProfile(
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

        final refCount = int.tryParse('${m['referral_count'] ?? 0}') ?? 0;

        if (!mounted) return;
        setState(() {
          _volunteer = updated;
          if (_totalReferrals == 0 && refCount > 0) {
            _totalReferrals = refCount;
          }
        });
      }
    } catch (_) {
      // Keep initial passed volunteer data on error
    }
  }

  Future<void> _fetchTeamStats() async {
    final code = widget.volunteer.user?.reffralCode;
    if (code == null || code.trim().isEmpty) return;

    setState(() => _isLoadingTeam = true);
    try {
      final response =
          await _apiClient.get(ApiConstants.referralVolunteer(code.trim()));
      final data = response.data;
      if (data is Map && data['data'] is Map) {
        final d = data['data'] as Map;
        setState(() {
          _totalReferrals = int.tryParse(
                  (d['total_referrals'] ?? d['referrals_count'] ?? 0)
                      .toString()) ??
              0;
          _activeReferrals = int.tryParse(
                  (d['active_referrals'] ?? d['active_count'] ?? 0)
                      .toString()) ??
              0;
          if (d['referrals'] is List) {
            _teamMembers = d['referrals'] as List;
          } else if (d['members'] is List) {
            _teamMembers = d['members'] as List;
          }
        });
      }
    } catch (_) {
      // Gracefully ignore if referral endpoint returns 404 or empty
    } finally {
      if (mounted) {
        setState(() => _isLoadingTeam = false);
      }
    }
  }

  Future<void> _launchPhone(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _launchEmail(String email) async {
    final uri = Uri(scheme: 'mailto', path: email);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _launchWhatsApp(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final uri = Uri.parse('https://wa.me/$cleaned');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _volunteer;
    final u = v.user;
    final photo = u?.photo;

    final skillsList = (v.skills ?? '')
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final addressSummary = [
      u?.address,
      u?.village,
      u?.taluka,
      u?.city,
      u?.district,
      u?.state,
      u?.pincode,
    ]
        .where(
            (e) => e != null && e.trim().isNotEmpty && e.toLowerCase() != 'null')
        .map((e) => e!.trim())
        .toSet()
        .join(', ');

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 240,
            pinned: true,
            backgroundColor: AppColors.primary,
            leading: IconButton(
              icon: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.arrow_back_ios_new_rounded,
                    color: Colors.white, size: 18),
              ),
              onPressed: () => Get.back(),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.primary,
                      AppColors.primary.withValues(alpha: 0.78),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: SafeArea(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(3.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.7),
                              width: 2.5),
                        ),
                        child: ClipOval(
                          child: Container(
                            width: 86,
                            height: 86,
                            color: Colors.white,
                            child: (photo != null && photo.isNotEmpty)
                                ? CachedNetworkImage(
                                    imageUrl: photo.startsWith('http')
                                        ? photo
                                        : '${ApiConstants.imageBaseUrl}$photo',
                                    fit: BoxFit.cover,
                                    errorWidget: (_, __, ___) => Icon(
                                      Icons.person_rounded,
                                      size: 44,
                                      color: AppColors.primary,
                                    ),
                                  )
                                : Icon(Icons.person_rounded,
                                    size: 44, color: AppColors.primary),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        u?.name ?? 'Volunteer',
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      if (u?.city != null && u!.city!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(CupertinoIcons.location_solid,
                                size: 13, color: Colors.white70),
                            const SizedBox(width: 4),
                            Text(
                              [u.city, u.state]
                                  .where((e) => e != null && e.trim().isNotEmpty)
                                  .join(', '),
                              style: const TextStyle(
                                fontSize: 13,
                                color: Colors.white70,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (u?.designation != null &&
                          u!.designation!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            u.designation!,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Quick Action Bar
                  if ((u?.phone != null && u!.phone!.isNotEmpty) ||
                      (u?.email != null && u!.email!.isNotEmpty))
                    Row(
                      children: [
                        if (u?.phone != null && u!.phone!.isNotEmpty)
                          Expanded(
                            child: _buildActionTile(
                              icon: Icons.call_rounded,
                              label: 'Call',
                              color: Colors.green,
                              onTap: () => _launchPhone(u.phone!),
                            ),
                          ),
                        if (u?.phone != null && u!.phone!.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildActionTile(
                              icon: Icons.chat_rounded,
                              label: 'WhatsApp',
                              color: const Color(0xFF16A34A),
                              onTap: () => _launchWhatsApp(u.phone!),
                            ),
                          ),
                        ],
                        if (u?.email != null && u!.email!.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildActionTile(
                              icon: Icons.email_rounded,
                              label: 'Email',
                              color: AppColors.primary,
                              onTap: () => _launchEmail(u.email!),
                            ),
                          ),
                        ],
                      ],
                    ),
                  const SizedBox(height: 16),

                  // Network / Team Bento Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.groups_rounded,
                                color: AppColors.primary, size: 20),
                            const SizedBox(width: 8),
                            const Text(
                              'Team & Network',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (_isLoadingTeam)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(),
                            ),
                          )
                        else ...[
                          Row(
                            children: [
                              Expanded(
                                child: _buildBentoStat(
                                  value: '$_totalReferrals',
                                  label: 'Total Members',
                                  color: AppColors.primary,
                                  icon: Icons.people_alt_rounded,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildBentoStat(
                                  value: '$_activeReferrals',
                                  label: 'Active Members',
                                  color: Colors.green,
                                  icon: Icons.verified_rounded,
                                ),
                              ),
                            ],
                          ),
                          if (_teamMembers.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Text(
                              'Connected Members',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey[600],
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 74,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: _teamMembers.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(width: 12),
                                itemBuilder: (_, i) {
                                  final m = _teamMembers[i];
                                  final map =
                                      m is Map ? m : <String, dynamic>{};
                                  final mName =
                                      (map['name'] ?? 'Member').toString();
                                  return SizedBox(
                                    width: 60,
                                    child: Column(
                                      children: [
                                        CircleAvatar(
                                          radius: 22,
                                          backgroundColor: AppColors.primary
                                              .withValues(alpha: 0.12),
                                          child: Text(
                                            mName.isNotEmpty
                                                ? mName[0].toUpperCase()
                                                : 'M',
                                            style: TextStyle(
                                              color: AppColors.primary,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          mName,
                                          style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w500),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2-Column Occupation & Referral Code
                  Row(
                    children: [
                      Expanded(
                        child: _buildMiniCard(
                          icon: Icons.work_outline_rounded,
                          label: 'Occupation',
                          value: (u?.occupation != null &&
                                  u!.occupation!.trim().isNotEmpty)
                              ? u.occupation!
                              : 'Community Member',
                          color: Colors.blue,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            final code = u?.reffralCode?.trim() ?? '';
                            if (code.isNotEmpty) {
                              Clipboard.setData(ClipboardData(text: code));
                              Get.snackbar(
                                'Copied',
                                'Referral code "$code" copied',
                                snackPosition: SnackPosition.BOTTOM,
                                duration: const Duration(seconds: 2),
                              );
                            }
                          },
                          child: _buildMiniCard(
                            icon: Icons.card_giftcard_rounded,
                            label: 'Referral Code',
                            value: (u?.reffralCode != null &&
                                    u!.reffralCode!.trim().isNotEmpty)
                                ? u.reffralCode!
                                : 'N/A',
                            color: Colors.purple,
                            showCopyIcon: u?.reffralCode != null &&
                                u!.reffralCode!.trim().isNotEmpty,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Skills Chips Card
                  if (skillsList.isNotEmpty ||
                      (v.bio != null && v.bio!.trim().isNotEmpty))
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (skillsList.isNotEmpty) ...[
                            const Text(
                              'Skills & Expertise',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: skillsList
                                  .map((s) => Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: AppColors.primary
                                              .withValues(alpha: 0.08),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          s,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ))
                                  .toList(),
                            ),
                          ],
                          if (v.bio != null && v.bio!.trim().isNotEmpty) ...[
                            if (skillsList.isNotEmpty) const SizedBox(height: 14),
                            const Text(
                              'About',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              v.bio!,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: Colors.grey[700],
                                height: 1.4,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),

                  // Compact Address Grid Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(CupertinoIcons.location_solid,
                                color: Colors.deepOrange, size: 18),
                            const SizedBox(width: 8),
                            const Text(
                              'Location & Address',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                          ],
                        ),
                        if (addressSummary.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.deepOrange.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              addressSummary,
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey[800],
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _buildGridCell(
                                  'State', u?.state ?? 'N/A'),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _buildGridCell(
                                  'District', u?.district ?? 'N/A'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: _buildGridCell(
                                  'Taluka', u?.taluka ?? 'N/A'),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _buildGridCell(
                                  'City', u?.city ?? 'N/A'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 30),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBentoStat({
    required String value,
    required String label,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[700],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    bool showCopyIcon = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, size: 20, color: color),
              if (showCopyIcon)
                Icon(Icons.copy_rounded, size: 15, color: Colors.grey[500]),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildGridCell(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11.5, color: Colors.grey[600]),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
