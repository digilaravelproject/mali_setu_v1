/// Live webinar feature permissions returned by `GET /api/webinars/{id}/config`.
/// Defaults to `false` for mic, camera, and screen share so participants
/// cannot enable them unless explicitly allowed by backend config.
class WebinarConfigData {
  final bool allowMic;
  final bool allowCamera;
  final bool allowScreenShare;

  const WebinarConfigData({
    this.allowMic = false,
    this.allowCamera = false,
    this.allowScreenShare = false,
  });

  factory WebinarConfigData.fromApiJson(Map<String, dynamic> json) {
    final raw = json['data'];
    final data = raw is Map<String, dynamic> ? raw : json;

    bool parseFlag(dynamic val) {
      if (val is bool) return val;
      if (val is num) return val != 0;
      if (val is String) {
        final lower = val.trim().toLowerCase();
        return lower == 'true' || lower == '1' || lower == 'yes';
      }
      return false;
    }

    return WebinarConfigData(
      allowMic: parseFlag(data['allow_mic'] ?? data['mic_enabled']),
      allowCamera: parseFlag(data['allow_camera'] ?? data['camera_enabled']),
      allowScreenShare: parseFlag(
        data['allow_screen_share'] ?? data['screen_share_enabled'],
      ),
    );
  }
}
