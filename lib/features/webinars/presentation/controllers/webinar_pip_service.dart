import 'dart:async';
import 'dart:io';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../data/models/agora_token_model.dart';
import '../../data/models/webinar_model.dart';
import '../../data/models/webinar_participants_model.dart';
import '../pages/webinar_live_screen.dart';
import 'webinars_controller.dart';

/// Holds the active Agora live webinar session and renders a draggable
/// Google Meet-style floating in-app PiP window when the user navigates back
/// without ending the call.
class WebinarPipService extends GetxService {
  static WebinarPipService get to =>
      Get.isRegistered<WebinarPipService>()
          ? Get.find<WebinarPipService>()
          : Get.put(WebinarPipService(), permanent: true);

  final Rx<Webinar?> activeWebinar = Rx<Webinar?>(null);
  RtcEngine? engine;
  AgoraJoinTokenData? tokenData;

  final RxBool isJoining = false.obs;
  final RxBool isJoined = false.obs;
  final RxBool joinTokenFailed = false.obs;
  final RxnInt hostRemoteUid = RxnInt();
  final RxList<int> remoteUids = <int>[].obs;
  final RxSet<int> mutedRemoteAudioUids = <int>{}.obs;
  final RxSet<int> speakingRemoteUids = <int>{}.obs;
  final RxBool isLocalSpeaking = false.obs;
  Timer? _localSpeakingHoldTimer;
  final Map<int, Timer> _remoteSpeakingHoldTimers = {};
  final RxSet<int> activeRemoteVideoUids = <int>{}.obs;
  final RxMap<int, String> remoteUserNames = <int, String>{}.obs;
  final RxMap<int, String> remoteUserPhotos = <int, String>{}.obs;
  final Rx<WebinarParticipantsData?> participantsData =
      Rx<WebinarParticipantsData?>(null);
  final Map<int, WebinarParticipant> _participantsById = {};
  final Map<int, String> _rawAccountByUid = {};
  final Set<int> _matchedMemberUids = {};
  int? _hostUserId;

  final RxBool isMicOn = false.obs;
  final RxBool isCameraOn = false.obs;
  final RxBool isFrontCamera = true.obs;
  final RxBool isScreenSharing = false.obs;
  final RxBool allowMic = false.obs;
  final RxBool allowCamera = false.obs;
  final RxBool allowScreenShare = false.obs;
  final RxBool isSpeakerPhoneOn = true.obs;
  final RxString audioRoute = 'speaker'.obs; // speaker | earpiece | bluetooth | off
  final RxBool hasBluetoothAudio = false.obs;
  final RxString bluetoothDeviceName = ''.obs;
  final RxBool hasWiredHeadset = false.obs;
  final RxString streamStatusText = "Connecting to live session...".obs;
  final RxString channelName = "".obs;

  static const MethodChannel _systemPipChannel = MethodChannel('com.malisetu.app/pip');
  static const MethodChannel _audioChannel = MethodChannel('com.malisetu.app/audio');

  final RxBool isInPipMode = false.obs;
  final RxBool isInSystemPipMode = false.obs;
  final Rx<Offset> pipOffset = const Offset(16, 90).obs;
  OverlayEntry? _pipOverlayEntry;

  @override
  void onInit() {
    super.onInit();
    if (Platform.isAndroid) {
      _systemPipChannel.setMethodCallHandler((call) async {
        if (call.method == 'onPipChanged') {
          final inPip = call.arguments == true;
          isInSystemPipMode.value = inPip;
          if (!inPip && isInPipMode.value && activeWebinar.value != null) {
            Future.delayed(const Duration(milliseconds: 120), () {
              if (WidgetsBinding.instance.lifecycleState ==
                      AppLifecycleState.resumed &&
                  !isInSystemPipMode.value &&
                  isInPipMode.value &&
                  activeWebinar.value != null) {
                restoreFromPip();
              }
            });
          }
        }
      });
    }
  }

  Future<void> _syncSystemPipState(bool enabled) async {
    if (!Platform.isAndroid) return;
    try {
      await _systemPipChannel.invokeMethod('setPipEnabled', {'enabled': enabled});
    } catch (e) {
      debugPrint('[System PiP Sync Error] $e');
    }
  }

  Future<void> refreshVolumeIndication() async {
    try {
      await engine?.enableAudioVolumeIndication(
        interval: 250,
        smooth: 3,
        reportVad: true,
      );
    } catch (_) {}
  }

  Future<bool> enterSystemPipMode() async {
    if (!Platform.isAndroid) return false;
    try {
      final res = await _systemPipChannel.invokeMethod<bool>('enterPip');
      return res ?? false;
    } catch (e) {
      debugPrint('[System PiP Enter Error] $e');
      return false;
    }
  }

  Future<void> refreshAudioDevices() async {
    if (!Platform.isAndroid) return;
    try {
      final res = await _audioChannel.invokeMapMethod<String, dynamic>('getAudioDevices');
      if (res != null) {
        hasBluetoothAudio.value = res['hasBluetooth'] == true;
        bluetoothDeviceName.value = (res['bluetoothName'] ?? '').toString();
        hasWiredHeadset.value = res['hasWiredHeadset'] == true;
      }
    } catch (e) {
      debugPrint('[Audio Devices Error] $e');
    }
  }

  Future<void> selectAudioRoute(String route) async {
    try {
      if (route == 'off') {
        await engine?.adjustPlaybackSignalVolume(0);
        isSpeakerPhoneOn.value = false;
        audioRoute.value = 'off';
        return;
      }

      await engine?.adjustPlaybackSignalVolume(100);
      if (Platform.isAndroid) {
        await _audioChannel.invokeMethod('setAudioRoute', {'route': route});
      }
      await engine?.setEnableSpeakerphone(route == 'speaker');
      isSpeakerPhoneOn.value = route == 'speaker';
      audioRoute.value = route;
    } catch (e) {
      debugPrint('[Select Audio Route Error] $e');
    }
  }

  bool isSessionActiveFor(int webinarId) {
    return activeWebinar.value?.id == webinarId && engine != null;
  }

  /// Starts or reuses an Agora session for [webinar].
  Future<void> startOrAttachSession(Webinar webinar) async {
    if (isSessionActiveFor(webinar.id)) {
      exitPipMode();
      activeWebinar.value = webinar;
      return;
    }

    // End any previous webinar session before starting a new one
    if (engine != null) {
      await endSession(silent: true);
    }

    activeWebinar.value = webinar;
    isJoining.value = true;
    isJoined.value = false;
    joinTokenFailed.value = false;
    hostRemoteUid.value = null;
    remoteUids.clear();
    mutedRemoteAudioUids.clear();
    speakingRemoteUids.clear();
    _localSpeakingHoldTimer?.cancel();
    _localSpeakingHoldTimer = null;
    for (final t in _remoteSpeakingHoldTimers.values) {
      t.cancel();
    }
    _remoteSpeakingHoldTimers.clear();
    isLocalSpeaking.value = false;
    activeRemoteVideoUids.clear();
    remoteUserNames.clear();
    remoteUserPhotos.clear();
    participantsData.value = null;
    _participantsById.clear();
    _rawAccountByUid.clear();
    _matchedMemberUids.clear();
    _hostUserId = webinar.createdBy;
    isMicOn.value = false;
    isCameraOn.value = false;
    isScreenSharing.value = false;
    allowMic.value = false;
    allowCamera.value = false;
    allowScreenShare.value = false;
    audioRoute.value = 'speaker';
    isSpeakerPhoneOn.value = true;
    refreshAudioDevices();
    streamStatusText.value = "Fetching live stream access...";

    final controller = Get.find<WebinarsController>();
    controller.isMicOn.value = false;
    controller.isCameraOn.value = false;

    // Fetch participants roster and feature config in parallel
    fetchParticipants(webinar.id);
    fetchWebinarConfig(webinar.id);

    try {
      final fetchedToken = await controller.getWebinarJoinToken(webinar.id);

      if (fetchedToken == null ||
          (fetchedToken.token.isEmpty && fetchedToken.appId.isEmpty)) {
        isJoining.value = false;
        joinTokenFailed.value = true;
        streamStatusText.value = fetchedToken?.message.isNotEmpty == true
            ? fetchedToken!.message
            : "Webinar meeting has not started yet or access is restricted.";
        return;
      }

      tokenData = fetchedToken;
      final appId = fetchedToken.appId;
      if (appId.isEmpty) {
        isJoining.value = false;
        joinTokenFailed.value = true;
        streamStatusText.value = "Agora App ID is missing from server response.";
        return;
      }

      final ch = fetchedToken.channel.isNotEmpty
          ? fetchedToken.channel
          : webinar.agoraChannel;
      channelName.value = ch;
      streamStatusText.value = "Joining channel: $ch...";

      engine = createAgoraRtcEngine();
      await engine!.initialize(RtcEngineContext(
        appId: appId,
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
      ));

      engine!.registerEventHandler(
        RtcEngineEventHandler(
          onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
            isJoined.value = true;
            isJoining.value = false;
            if (hostRemoteUid.value == null) {
              streamStatusText.value = "Waiting for host to join...";
            }
          },
          onConnectionStateChanged: (RtcConnection connection,
              ConnectionStateType state, ConnectionChangedReasonType reason) {
            if (state == ConnectionStateType.connectionStateConnected) {
              isJoined.value = true;
              isJoining.value = false;
              if (hostRemoteUid.value == null) {
                streamStatusText.value = "Waiting for host to join...";
              }
            } else if (state == ConnectionStateType.connectionStateFailed) {
              isJoining.value = false;
              joinTokenFailed.value = true;
              streamStatusText.value = "Connection failed: ${reason.name}";
            }
          },
          onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
            if (!remoteUids.contains(remoteUid)) {
              remoteUids.add(remoteUid);
            }
            _resolveParticipantForUid(remoteUid);
            _fetchAgoraUserInfo(remoteUid);
            if (!remoteUserNames.containsKey(remoteUid)) {
              fetchParticipants(webinar.id);
            }
            isJoined.value = true;
            isJoining.value = false;
            streamStatusText.value = "Live";
          },
          onUserInfoUpdated: (int uid, UserInfo info) {
            final account = info.userAccount?.trim() ?? '';
            if (account.isNotEmpty) {
              _rawAccountByUid[uid] = account;
              _resolveParticipantForUid(uid);
              if (!remoteUserNames.containsKey(uid)) {
                fetchParticipants(webinar.id);
              }
            }
          },
          onUserOffline: (RtcConnection connection, int remoteUid,
              UserOfflineReasonType reason) {
            remoteUids.remove(remoteUid);
            remoteUserNames.remove(remoteUid);
            remoteUserPhotos.remove(remoteUid);
            _rawAccountByUid.remove(remoteUid);
            _matchedMemberUids.remove(remoteUid);
            mutedRemoteAudioUids.remove(remoteUid);
            speakingRemoteUids.remove(remoteUid);
            activeRemoteVideoUids.remove(remoteUid);
            if (hostRemoteUid.value == remoteUid) {
              hostRemoteUid.value = null;
              streamStatusText.value = "Speaker paused or ended the stream.";
            }
          },
          onUserMuteAudio: (RtcConnection connection, int remoteUid, bool muted) {
            if (muted) {
              mutedRemoteAudioUids.add(remoteUid);
              _remoteSpeakingHoldTimers.remove(remoteUid)?.cancel();
              speakingRemoteUids.remove(remoteUid);
            } else {
              mutedRemoteAudioUids.remove(remoteUid);
            }
          },
          onAudioVolumeIndication: (RtcConnection connection,
              List<AudioVolumeInfo> speakers, int speakerNumber, int totalVolume) {
            bool localActive = false;
            final activeRemotes = <int>{};
            for (final s in speakers) {
              final uid = s.uid ?? 0;
              final vol = s.volume ?? 0;
              if (uid == 0) {
                if (isMicOn.value && vol >= 3) {
                  localActive = true;
                }
              } else {
                if (!mutedRemoteAudioUids.contains(uid) && vol >= 3) {
                  activeRemotes.add(uid);
                }
              }
            }

            if (!isMicOn.value) {
              _localSpeakingHoldTimer?.cancel();
              _localSpeakingHoldTimer = null;
              if (isLocalSpeaking.value) isLocalSpeaking.value = false;
            } else if (localActive) {
              _localSpeakingHoldTimer?.cancel();
              _localSpeakingHoldTimer = null;
              if (!isLocalSpeaking.value) isLocalSpeaking.value = true;
            } else if (isLocalSpeaking.value && _localSpeakingHoldTimer == null) {
              _localSpeakingHoldTimer = Timer(const Duration(milliseconds: 250), () {
                _localSpeakingHoldTimer = null;
                isLocalSpeaking.value = false;
              });
            }

            for (final uid in activeRemotes) {
              _remoteSpeakingHoldTimers.remove(uid)?.cancel();
              speakingRemoteUids.add(uid);
            }
            for (final uid in speakingRemoteUids.toList()) {
              if (!activeRemotes.contains(uid) &&
                  !_remoteSpeakingHoldTimers.containsKey(uid)) {
                _remoteSpeakingHoldTimers[uid] =
                    Timer(const Duration(milliseconds: 250), () {
                  _remoteSpeakingHoldTimers.remove(uid);
                  speakingRemoteUids.remove(uid);
                });
              }
            }
          },
          onUserMuteVideo: (RtcConnection connection, int remoteUid, bool muted) {
            if (muted) {
              activeRemoteVideoUids.remove(remoteUid);
            } else {
              activeRemoteVideoUids.add(remoteUid);
            }
          },
          onRemoteVideoStateChanged: (RtcConnection connection, int remoteUid,
              RemoteVideoState state, RemoteVideoStateReason reason, int elapsed) {
            if (state == RemoteVideoState.remoteVideoStateDecoding ||
                state == RemoteVideoState.remoteVideoStateStarting) {
              activeRemoteVideoUids.add(remoteUid);
            } else if (state == RemoteVideoState.remoteVideoStateStopped ||
                state == RemoteVideoState.remoteVideoStateFrozen ||
                state == RemoteVideoState.remoteVideoStateFailed) {
              activeRemoteVideoUids.remove(remoteUid);
            }
          },
          onTokenPrivilegeWillExpire: (RtcConnection connection, String token) async {
            final active = activeWebinar.value;
            if (active == null) return;
            final refreshed = await controller.getWebinarJoinToken(active.id);
            if (refreshed != null && refreshed.token.isNotEmpty) {
              await engine?.renewToken(refreshed.token);
            }
          },
          onLocalVideoStateChanged: (VideoSourceType source,
              LocalVideoStreamState state, LocalVideoStreamReason reason) {
            if (source == VideoSourceType.videoSourceScreen) {
              if (state == LocalVideoStreamState.localVideoStreamStateStopped ||
                  state == LocalVideoStreamState.localVideoStreamStateFailed) {
                isScreenSharing.value = false;
              }
            }
          },
          onError: (ErrorCodeType err, String msg) {
            debugPrint("[Agora Error] $err - $msg");
          },
        ),
      );

      await engine!.enableVideo();
      await engine!.enableLocalVideo(false);
      await engine!.enableAudio();
      await engine!.enableAudioVolumeIndication(
        interval: 250,
        smooth: 3,
        reportVad: true,
      );
      await engine!.setClientRole(role: ClientRoleType.clientRoleBroadcaster);
      try {
        await engine!.setDefaultAudioRouteToSpeakerphone(isSpeakerPhoneOn.value);
      } catch (e) {
        debugPrint("[Agora Audio Route Error] $e");
      }

      await engine!.muteLocalAudioStream(true);
      await engine!.muteLocalVideoStream(true);
      await _syncSystemPipState(true);

      const channelMediaOptions = ChannelMediaOptions(
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
        clientRoleType: ClientRoleType.clientRoleBroadcaster,
        publishCameraTrack: false,
        publishMicrophoneTrack: false,
        autoSubscribeAudio: true,
        autoSubscribeVideo: true,
      );

      if (fetchedToken.userAccount.isNotEmpty &&
          int.tryParse(fetchedToken.userAccount) == null) {
        await engine!.joinChannelWithUserAccount(
          token: fetchedToken.token,
          channelId: ch,
          userAccount: fetchedToken.userAccount,
          options: channelMediaOptions,
        );
      } else {
        await engine!.joinChannel(
          token: fetchedToken.token,
          channelId: ch,
          uid: fetchedToken.uid,
          options: channelMediaOptions,
        );
      }

      Future.delayed(const Duration(seconds: 12), () {
        if (!isJoined.value && isJoining.value) {
          isJoining.value = false;
          joinTokenFailed.value = true;
          streamStatusText.value =
              "Connecting took too long. Host may still be preparing the live stream.";
        }
      });
    } catch (e) {
      debugPrint("[Agora Init Error] $e");
      isJoining.value = false;
      joinTokenFailed.value = true;
      streamStatusText.value = "Failed to connect to live stream: $e";
    }
  }

  /// Minimizes the live session into a draggable floating PiP card.
  void enterPipMode() {
    if (engine == null || activeWebinar.value == null) return;
    if (isInPipMode.value && _pipOverlayEntry != null) return;

    final overlay = Get.key.currentState?.overlay;
    if (overlay == null) return;

    isInPipMode.value = true;
    _pipOverlayEntry = OverlayEntry(
      builder: (ctx) => _FloatingWebinarPip(service: this),
    );
    overlay.insert(_pipOverlayEntry!);
  }

  /// Removes the floating PiP card without ending the Agora session.
  void exitPipMode() {
    _pipOverlayEntry?.remove();
    _pipOverlayEntry = null;
    isInPipMode.value = false;
  }

  /// Re-opens the full WebinarLiveScreen from the floating PiP card.
  void restoreFromPip() {
    final webinar = activeWebinar.value;
    exitPipMode();
    if (webinar != null) {
      Get.to(
        () => WebinarLiveScreen(webinar: webinar),
        transition: Transition.fadeIn,
      );
    }
  }

  Future<void> fetchWebinarConfig(int webinarId) async {
    if (!Get.isRegistered<WebinarsController>()) return;
    final cfg = await Get.find<WebinarsController>().getWebinarConfig(webinarId);
    if (activeWebinar.value?.id != webinarId) return;

    allowMic.value = cfg.allowMic;
    allowCamera.value = cfg.allowCamera;
    allowScreenShare.value = cfg.allowScreenShare;

    if (!cfg.allowMic && isMicOn.value) {
      isMicOn.value = false;
      isLocalSpeaking.value = false;
      await engine?.muteLocalAudioStream(true);
      await engine?.updateChannelMediaOptions(
        const ChannelMediaOptions(publishMicrophoneTrack: false),
      );
    }
    if (!cfg.allowCamera && isCameraOn.value) {
      isCameraOn.value = false;
      await engine?.muteLocalVideoStream(true);
      await engine?.stopPreview();
      await engine?.enableLocalVideo(false);
    }
    if (!cfg.allowScreenShare && isScreenSharing.value) {
      isScreenSharing.value = false;
      await engine?.stopScreenCapture();
    }
  }

  Future<void> fetchParticipants(int webinarId) async {
    if (!Get.isRegistered<WebinarsController>()) return;
    final data = await Get.find<WebinarsController>().getWebinarParticipants(webinarId);
    if (data == null) return;
    if (activeWebinar.value?.id != webinarId) return;

    participantsData.value = data;
    _participantsById.clear();

    if (data.host != null) {
      _hostUserId = data.host!.id;
      _participantsById[data.host!.id] = data.host!;
    }
    for (final m in data.members) {
      _participantsById[m.id] = m;
    }

    for (final uid in remoteUids) {
      _resolveParticipantForUid(uid);
    }
    _reconcileHostFallback();
  }

  Future<void> _fetchAgoraUserInfo(int uid) async {
    if (engine == null) return;
    try {
      final info = await engine!.getUserInfoByUid(uid);
      final account = info.userAccount?.trim() ?? '';
      if (account.isNotEmpty) {
        _rawAccountByUid[uid] = account;
        _resolveParticipantForUid(uid);
        _reconcileHostFallback();
      }
    } catch (_) {
      // Ignore if remote user hasn't registered a userAccount (numeric UID join)
    }
  }

  void _resolveParticipantForUid(int uid) {
    final account = (_rawAccountByUid[uid] ?? '').trim();
    final lower = account.toLowerCase();
    bool isHostAccount = lower.startsWith('host-');

    int? parsedUserId;
    if (account.isNotEmpty) {
      final match = RegExp(r'(\d+)$').firstMatch(account);
      if (match != null) {
        parsedUserId = int.tryParse(match.group(1)!);
      }
    }
    parsedUserId ??= uid;

    if (isHostAccount || (_hostUserId != null && parsedUserId == _hostUserId)) {
      _matchedMemberUids.remove(uid);
      hostRemoteUid.value = uid;
      final host = participantsData.value?.host;
      final hostName = host != null && host.name.isNotEmpty
          ? host.name
          : (activeWebinar.value?.hostName.isNotEmpty == true
              ? activeWebinar.value!.hostName
              : (activeWebinar.value?.speaker.name ?? ''));
      if (hostName.isNotEmpty) {
        remoteUserNames[uid] = hostName;
      }
      if (host != null && host.photo.isNotEmpty) {
        remoteUserPhotos[uid] = host.photo;
      }
      return;
    }

    final participant = _participantsById[parsedUserId];
    if (participant != null) {
      _matchedMemberUids.add(uid);
      if (participant.name.isNotEmpty) {
        remoteUserNames[uid] = participant.name;
      }
      if (participant.photo.isNotEmpty) {
        remoteUserPhotos[uid] = participant.photo;
      }
    }
  }

  /// Fallback when Host joins from Web SDK with a numeric UID (no userAccount)
  /// while participants API confirms `host.is_live == true`.
  void _reconcileHostFallback() {
    if (hostRemoteUid.value != null) return;
    final host = participantsData.value?.host;
    if (host == null || !host.isLive) return;

    final unmatched =
        remoteUids.where((u) => !_matchedMemberUids.contains(u)).toList();
    if (unmatched.length == 1) {
      final uid = unmatched.first;
      hostRemoteUid.value = uid;
      if (host.name.isNotEmpty) {
        remoteUserNames[uid] = host.name;
      }
      if (host.photo.isNotEmpty) {
        remoteUserPhotos[uid] = host.photo;
      }
    }
  }

  /// Leaves the Agora channel, releases resources, and removes PiP if active.
  Future<void> endSession({bool silent = false}) async {
    await _syncSystemPipState(false);
    isInSystemPipMode.value = false;
    exitPipMode();
    try {
      if (isScreenSharing.value && engine != null) {
        await engine!.stopScreenCapture();
        isScreenSharing.value = false;
      }
      if (engine != null) {
        await engine!.leaveChannel();
        await engine!.release();
        engine = null;
      }
    } catch (e) {
      debugPrint("[Agora Leave Error] $e");
    }
    activeWebinar.value = null;
    isJoined.value = false;
    isJoining.value = false;
    allowMic.value = false;
    allowCamera.value = false;
    allowScreenShare.value = false;
    hostRemoteUid.value = null;
    remoteUids.clear();
    activeRemoteVideoUids.clear();
    mutedRemoteAudioUids.clear();
    speakingRemoteUids.clear();
    _localSpeakingHoldTimer?.cancel();
    _localSpeakingHoldTimer = null;
    for (final t in _remoteSpeakingHoldTimers.values) {
      t.cancel();
    }
    _remoteSpeakingHoldTimers.clear();
    isLocalSpeaking.value = false;
    remoteUserNames.clear();
    remoteUserPhotos.clear();
    participantsData.value = null;
    _participantsById.clear();
    _rawAccountByUid.clear();
    _matchedMemberUids.clear();
    _hostUserId = null;
  }
}

class _FloatingWebinarPip extends StatelessWidget {
  final WebinarPipService service;

  const _FloatingWebinarPip({required this.service});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    const double pipWidth = 136;
    const double pipHeight = 192;

    return Obx(() {
      final webinar = service.activeWebinar.value;
      if (webinar == null || !service.isInPipMode.value) {
        return const SizedBox.shrink();
      }

      final offset = service.pipOffset.value;
      final hostUid = service.hostRemoteUid.value;
      final hasHostVideo =
          hostUid != null && service.activeRemoteVideoUids.contains(hostUid);
      final hasLocalVideo = service.isCameraOn.value && service.engine != null;

      if (service.isInSystemPipMode.value) {
        final hostLabel = webinar.speaker.name.isNotEmpty
            ? "${webinar.speaker.name} (Host)"
            : (webinar.hostName.isNotEmpty
                ? "${webinar.hostName} (Host)"
                : webinar.title);
        final isHostMuted = hostUid == null ||
            service.mutedRemoteAudioUids.contains(hostUid);
        final isHostSpeaking = !isHostMuted &&
            service.speakingRemoteUids.contains(hostUid);

        return Positioned.fill(
          child: Material(
            color: const Color(0xFF131314),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (hasHostVideo && service.engine != null)
                  AgoraVideoView(
                    controller: VideoViewController.remote(
                      rtcEngine: service.engine!,
                      canvas: VideoCanvas(uid: hostUid),
                      connection: RtcConnection(channelId: service.channelName.value),
                    ),
                  )
                else if (hostUid != null)
                  Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: const Color(0xFF8E24AA),
                        shape: BoxShape.circle,
                        border: isHostSpeaking
                            ? Border.all(
                                color: const Color(0xFF8AB4F8),
                                width: 2.2,
                              )
                            : null,
                        boxShadow: isHostSpeaking
                            ? [
                                BoxShadow(
                                  color: const Color(0xFF8AB4F8)
                                      .withValues(alpha: 0.5),
                                  blurRadius: 12,
                                  spreadRadius: 2,
                                ),
                              ]
                            : null,
                      ),
                      child: Center(
                        child: Text(
                          (webinar.speaker.name.isNotEmpty
                                  ? webinar.speaker.name[0]
                                  : "H")
                              .toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedNetworkImage(
                        imageUrl: webinar.videoThumbnailUrl,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => const ColoredBox(
                          color: Color(0xFF131314),
                        ),
                      ),
                      Container(color: Colors.black.withValues(alpha: 0.48)),
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(
                              Icons.live_tv_rounded,
                              color: Colors.white70,
                              size: 24,
                            ),
                            SizedBox(height: 6),
                            Text(
                              "Waiting for host to join...",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                Positioned(
                  left: 8,
                  right: 56,
                  bottom: 10,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.58),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isHostMuted)
                            const Icon(
                              Icons.mic_off_rounded,
                              size: 11,
                              color: Colors.white70,
                            )
                          else if (isHostSpeaking)
                            const WebinarSpeakingWaveIndicator(size: 11)
                          else
                            const Icon(
                              Icons.mic_rounded,
                              size: 11,
                              color: Color(0xFF34A853),
                            ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              hostLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: _buildMiniLocalPipPreview(
                    service: service,
                    hasLocalVideo: hasLocalVideo,
                    width: 42,
                    height: 56,
                  ),
                ),
              ],
            ),
          ),
        );
      }

      return Positioned(
        left: offset.dx.clamp(8.0, size.width - pipWidth - 8.0),
        top: offset.dy.clamp(40.0, size.height - pipHeight - 24.0),
        child: Material(
          color: Colors.transparent,
          child: GestureDetector(
            onPanUpdate: (details) {
              final next = service.pipOffset.value + details.delta;
              service.pipOffset.value = Offset(
                next.dx.clamp(8.0, size.width - pipWidth - 8.0),
                next.dy.clamp(40.0, size.height - pipHeight - 24.0),
              );
            },
            onTap: service.restoreFromPip,
            child: Container(
              width: pipWidth,
              height: pipHeight,
              decoration: BoxDecoration(
                color: const Color(0xFF202124),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white24, width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.55),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (hasHostVideo && service.engine != null)
                      AgoraVideoView(
                        controller: VideoViewController.remote(
                          rtcEngine: service.engine!,
                          canvas: VideoCanvas(uid: hostUid),
                          connection: RtcConnection(channelId: service.channelName.value),
                        ),
                      )
                    else if (hostUid != null)
                      Center(
                        child: CircleAvatar(
                          radius: 26,
                          backgroundColor: const Color(0xFF8E24AA),
                          child: Text(
                            (webinar.speaker.name.isNotEmpty
                                    ? webinar.speaker.name[0]
                                    : "H")
                                .toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      )
                    else
                      Stack(
                        fit: StackFit.expand,
                        children: [
                          CachedNetworkImage(
                            imageUrl: webinar.videoThumbnailUrl,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => const Center(
                              child: Icon(Icons.live_tv_rounded, color: Colors.white38, size: 32),
                            ),
                          ),
                          Container(color: Colors.black.withValues(alpha: 0.45)),
                        ],
                      ),

                    // Mini self-view in corner
                    Positioned(
                      right: 6,
                      bottom: 30,
                      child: _buildMiniLocalPipPreview(
                        service: service,
                        hasLocalVideo: hasLocalVideo,
                        width: 38,
                        height: 50,
                      ),
                    ),

                    // Top-left LIVE pill
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEA4335),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          "LIVE",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),

                    // Top-right Close / End Call button
                    Positioned(
                      top: 5,
                      right: 5,
                      child: GestureDetector(
                        onTap: () => service.endSession(),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close_rounded, color: Colors.white, size: 14),
                        ),
                      ),
                    ),

                    // Bottom label
                    Positioned(
                      left: 6,
                      right: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          webinar.speaker.name.isNotEmpty
                              ? "${webinar.speaker.name} (Host)"
                              : webinar.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _buildMiniLocalPipPreview({
    required WebinarPipService service,
    required bool hasLocalVideo,
    required double width,
    required double height,
  }) {
    const initial = 'Y';
    final isMicOn = service.isMicOn.value;
    final isSpeaking = isMicOn && service.isLocalSpeaking.value;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF28292C),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isSpeaking ? const Color(0xFF8AB4F8) : Colors.white30,
          width: isSpeaking ? 1.8 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: isSpeaking
                ? const Color(0xFF8AB4F8).withValues(alpha: 0.4)
                : Colors.black.withValues(alpha: 0.45),
            blurRadius: isSpeaking ? 8 : 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasLocalVideo)
              AgoraVideoView(
                controller: VideoViewController(
                  rtcEngine: service.engine!,
                  canvas: const VideoCanvas(uid: 0),
                ),
              )
            else
              Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: width * 0.56,
                  height: width * 0.56,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A73E8),
                    shape: BoxShape.circle,
                    border: isSpeaking
                        ? Border.all(color: const Color(0xFF8AB4F8), width: 1.5)
                        : null,
                    boxShadow: isSpeaking
                        ? [
                            BoxShadow(
                              color: const Color(0xFF8AB4F8).withValues(alpha: 0.55),
                              blurRadius: 8,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                  child: Center(
                    child: Text(
                      initial,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: width * 0.24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 3,
              bottom: 3,
              child: Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: !isMicOn
                    ? const Icon(Icons.mic_off_rounded, size: 10, color: Colors.white70)
                    : isSpeaking
                        ? const WebinarSpeakingWaveIndicator(size: 10)
                        : const Icon(Icons.mic_rounded, size: 10, color: Color(0xFF34A853)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WebinarSpeakingWaveIndicator extends StatefulWidget {
  final double size;
  const WebinarSpeakingWaveIndicator({super.key, this.size = 14});

  @override
  State<WebinarSpeakingWaveIndicator> createState() =>
      _WebinarSpeakingWaveIndicatorState();
}

class _WebinarSpeakingWaveIndicatorState
    extends State<WebinarSpeakingWaveIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return AnimatedBuilder(
      animation: _animController,
      builder: (context, _) {
        final t = _animController.value;
        final h1 = (s * 0.28) + (t * s * 0.56);
        final h2 = (s * 0.85) - (t * s * 0.42);
        final h3 = (s * 0.42) + (t * s * 0.42);
        return SizedBox(
          width: s,
          height: s,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _bar(h1, s),
              _bar(h2, s),
              _bar(h3, s),
            ],
            ),
        );
      },
    );
  }

  Widget _bar(double height, double size) {
    return Container(
      width: size * 0.18,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF8AB4F8),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
