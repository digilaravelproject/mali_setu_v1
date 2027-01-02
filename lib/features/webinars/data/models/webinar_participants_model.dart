class WebinarParticipant {
  final int id;
  final String name;
  final String photo;
  final String role;
  final String details;
  final bool isRegistered;
  final bool isLive;
  final String firstSeenAt;

  const WebinarParticipant({
    required this.id,
    required this.name,
    this.photo = '',
    this.role = 'participant',
    this.details = '',
    this.isRegistered = false,
    this.isLive = false,
    this.firstSeenAt = '',
  });

  bool get isHost => role.toLowerCase() == 'host';
  bool get hasLeft => !isLive && firstSeenAt.isNotEmpty;

  factory WebinarParticipant.fromJson(Map<String, dynamic> json) {
    String cleanStr(dynamic val) {
      if (val == null) return '';
      final s = val.toString().trim();
      return s == 'null' ? '' : s;
    }

    int parseInt(dynamic val) {
      if (val is int) return val;
      return int.tryParse(val?.toString() ?? '0') ?? 0;
    }

    bool parseBool(dynamic val) {
      return val == true ||
          val == 1 ||
          val?.toString() == '1' ||
          val?.toString().toLowerCase() == 'true';
    }

    return WebinarParticipant(
      id: parseInt(json['id']),
      name: cleanStr(json['name']),
      photo: cleanStr(json['photo']),
      role: cleanStr(json['role']).isNotEmpty
          ? cleanStr(json['role'])
          : 'participant',
      details: cleanStr(json['details']),
      isRegistered: parseBool(json['is_registered']),
      isLive: parseBool(json['is_live']),
      firstSeenAt: cleanStr(json['first_seen_at']),
    );
  }
}

class WebinarParticipantsData {
  final int webinarId;
  final String title;
  final int total;
  final int registrationsCount;
  final int joinedCount;
  final int membersCount;
  final bool liveRosterAvailable;
  final WebinarParticipant? host;
  final List<WebinarParticipant> members;

  const WebinarParticipantsData({
    required this.webinarId,
    required this.title,
    this.total = 0,
    this.registrationsCount = 0,
    this.joinedCount = 0,
    this.membersCount = 0,
    this.liveRosterAvailable = false,
    this.host,
    this.members = const [],
  });

  factory WebinarParticipantsData.fromApiJson(Map<String, dynamic> json) {
    final rawData = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;

    int parseInt(dynamic val) {
      if (val is int) return val;
      return int.tryParse(val?.toString() ?? '0') ?? 0;
    }

    bool parseBool(dynamic val) {
      return val == true ||
          val == 1 ||
          val?.toString() == '1' ||
          val?.toString().toLowerCase() == 'true';
    }

    WebinarParticipant? host;
    if (rawData['host'] is Map<String, dynamic>) {
      host = WebinarParticipant.fromJson(
        rawData['host'] as Map<String, dynamic>,
      );
    }

    final members = <WebinarParticipant>[];
    if (rawData['members'] is List) {
      for (final item in rawData['members'] as List) {
        if (item is Map<String, dynamic>) {
          members.add(WebinarParticipant.fromJson(item));
        }
      }
    }

    return WebinarParticipantsData(
      webinarId: parseInt(rawData['webinar_id']),
      title: (rawData['title'] ?? '').toString(),
      total: parseInt(json['total'] ?? rawData['total']),
      registrationsCount: parseInt(rawData['registrations_count']),
      joinedCount: parseInt(rawData['joined_count']),
      membersCount: parseInt(rawData['members_count']),
      liveRosterAvailable: parseBool(rawData['live_roster_available']),
      host: host,
      members: members,
    );
  }
}
