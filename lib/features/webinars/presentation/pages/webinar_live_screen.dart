import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:edu_cluezer/features/Auth/service/auth_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../../core/widgets/whatsapp_support_fab.dart';
import '../../../../widgets/custom_snack_bar.dart';
import '../../data/models/webinar_model.dart';
import '../controllers/webinar_pip_service.dart';
import '../controllers/webinars_controller.dart';

class WebinarLiveScreen extends StatefulWidget {
  final Webinar webinar;

  const WebinarLiveScreen({
    super.key,
    required this.webinar,
  });

  @override
  State<WebinarLiveScreen> createState() => _WebinarLiveScreenState();
}

class _WebinarLiveScreenState extends State<WebinarLiveScreen> {
  final controller = Get.find<WebinarsController>();
  final WebinarPipService _pip = WebinarPipService.to;
  final ScrollController _commentsScrollController = ScrollController();
  final PageController _participantPageController = PageController();

  int? _pinnedRemoteUid; // User-pinned remote UID (null = default host)
  bool _isLocalPinned = false; // True when user pins "You" to top stage
  bool _isUnpinned = false; // True when user explicitly unpins to view full grid
  bool _isMainExpanded = false;
  int _currentParticipantPage = 0;
  final RxInt _seenChatCount = 0.obs;
  bool _isChatSheetOpen = false;
  Offset? _floatingSelfOffset;

  @override
  void initState() {
    super.initState();
    WhatsAppSupportFab.setSuppressed(true);
    final isRestoring = _pip.isSessionActiveFor(widget.webinar.id);
    if (!isRestoring) {
      controller.chatMessages.clear();
      controller.qaMessages.clear();
      controller.liveViewerCount.value = widget.webinar.registeredCount;
    }
    controller.fetchWebinarComments(widget.webinar.id, isRefresh: true);
    _pip.startOrAttachSession(widget.webinar);
  }

  void _minimizeToPip() {
    if (_pip.engine != null) {
      _pip.enterPipMode();
    }
    Get.back();
  }

  Future<void> _endCallAndExit() async {
    await _pip.endSession();
    Get.back();
    CustomSnackBar.showInfo(message: "Left live webinar");
  }

  Future<void> _toggleMic() async {
    if (!_pip.allowMic.value) return;
    final engine = _pip.engine;
    if (engine == null || !_pip.isJoined.value) {
      CustomSnackBar.showInfo(message: "Connecting to stream, please wait...");
      return;
    }

    if (!_pip.isMicOn.value) {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        CustomSnackBar.showError(message: "Microphone permission is required to speak.");
        return;
      }
      try {
        await engine.muteLocalAudioStream(false);
        await engine.updateChannelMediaOptions(
          const ChannelMediaOptions(publishMicrophoneTrack: true),
        );
        await _pip.refreshVolumeIndication();
        _pip.isMicOn.value = true;
        controller.isMicOn.value = true;
      } catch (e) {
        debugPrint("[Mic On Error] $e");
      }
    } else {
      try {
        await engine.updateChannelMediaOptions(
          const ChannelMediaOptions(publishMicrophoneTrack: false),
        );
        await engine.muteLocalAudioStream(true);
        _pip.isMicOn.value = false;
        _pip.isLocalSpeaking.value = false;
        controller.isMicOn.value = false;
      } catch (e) {
        debugPrint("[Mic Off Error] $e");
      }
    }
  }

  Future<void> _toggleCamera() async {
    if (!_pip.allowCamera.value) return;
    final engine = _pip.engine;
    if (engine == null || !_pip.isJoined.value) {
      CustomSnackBar.showInfo(message: "Connecting to stream, please wait...");
      return;
    }

    if (!_pip.isCameraOn.value) {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        CustomSnackBar.showError(message: "Camera permission is required to turn on video.");
        return;
      }
      try {
        await engine.enableLocalVideo(true);
        await engine.muteLocalVideoStream(false);
        await engine.startPreview();
        await engine.updateChannelMediaOptions(
          const ChannelMediaOptions(publishCameraTrack: true),
        );
        await _pip.refreshVolumeIndication();
        _pip.isCameraOn.value = true;
        controller.isCameraOn.value = true;
      } catch (e) {
        debugPrint("[Camera On Error] $e");
      }
    } else {
      try {
        await engine.updateChannelMediaOptions(
          const ChannelMediaOptions(publishCameraTrack: false),
        );
        await engine.muteLocalVideoStream(true);
        await engine.stopPreview();
        await engine.enableLocalVideo(false);
        await _pip.refreshVolumeIndication();
        _pip.isCameraOn.value = false;
        controller.isCameraOn.value = false;
      } catch (e) {
        debugPrint("[Camera Off Error] $e");
      }
    }
  }

  Future<void> _switchCamera() async {
    final engine = _pip.engine;
    if (engine != null && _pip.isCameraOn.value) {
      HapticFeedback.lightImpact();
      await engine.switchCamera();
      _pip.isFrontCamera.value = !_pip.isFrontCamera.value;
    }
  }

  Future<void> _openAudioRouteSheet() async {
    final engine = _pip.engine;
    if (engine == null || !_pip.isJoined.value) {
      CustomSnackBar.showInfo(message: "Connecting to stream, please wait...");
      return;
    }
    HapticFeedback.lightImpact();
    await _pip.refreshAudioDevices();

    Get.bottomSheet(
      Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
        decoration: const BoxDecoration(
          color: Color(0xFF1F2023),
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Obx(() {
          final currentRoute = _pip.audioRoute.value;
          final hasBt = _pip.hasBluetoothAudio.value;
          final btName = _pip.bluetoothDeviceName.value.trim();
          final hasWired = _pip.hasWiredHeadset.value;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                "Audio output",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              if (hasBt)
                _buildAudioRouteTile(
                  icon: Icons.bluetooth_audio_rounded,
                  label: btName.isNotEmpty ? btName : "Bluetooth",
                  isSelected: currentRoute == 'bluetooth',
                  onTap: () async {
                    await _pip.selectAudioRoute('bluetooth');
                    Get.back();
                  },
                ),
              _buildAudioRouteTile(
                icon: Icons.volume_up_rounded,
                label: "Speaker",
                isSelected: currentRoute == 'speaker',
                onTap: () async {
                  await _pip.selectAudioRoute('speaker');
                  Get.back();
                },
              ),
              _buildAudioRouteTile(
                icon: hasWired
                    ? Icons.headphones_rounded
                    : Icons.phone_in_talk_rounded,
                label: hasWired ? "Earphones" : "Phone",
                isSelected: currentRoute == 'earpiece',
                onTap: () async {
                  await _pip.selectAudioRoute('earpiece');
                  Get.back();
                },
              ),
              _buildAudioRouteTile(
                icon: Icons.volume_off_rounded,
                label: "Audio off",
                isSelected: currentRoute == 'off',
                onTap: () async {
                  await _pip.selectAudioRoute('off');
                  Get.back();
                },
              ),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildAudioRouteTile({
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      leading: Icon(
        icon,
        color: isSelected ? const Color(0xFF8AB4F8) : Colors.white70,
        size: 22,
      ),
      title: Text(
        label,
        style: TextStyle(
          color: isSelected ? const Color(0xFF8AB4F8) : Colors.white,
          fontSize: 14.5,
          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      trailing: isSelected
          ? const Icon(Icons.check_rounded, color: Color(0xFF8AB4F8), size: 20)
          : null,
      onTap: onTap,
    );
  }

  Future<void> _toggleScreenShare() async {
    if (!_pip.allowScreenShare.value) return;
    final engine = _pip.engine;
    if (engine == null || !_pip.isJoined.value) {
      CustomSnackBar.showInfo(message: "Connecting to stream, please wait...");
      return;
    }

    HapticFeedback.mediumImpact();

    if (!_pip.isScreenSharing.value) {
      try {
        if (_pip.isCameraOn.value) {
          try {
            await engine.muteLocalVideoStream(true);
            await engine.stopPreview();
            await engine.enableLocalVideo(false);
            _pip.isCameraOn.value = false;
            controller.isCameraOn.value = false;
          } catch (e) {
            debugPrint("[Camera Pause Error] $e");
          }
        }

        await engine.startScreenCapture(
          const ScreenCaptureParameters2(
            captureAudio: true,
            captureVideo: true,
            videoParams: ScreenVideoParameters(
              dimensions: VideoDimensions(width: 1280, height: 720),
              frameRate: 15,
              bitrate: 1000,
            ),
          ),
        );

        await engine.enableVideo();
        await engine.enableLocalVideo(true);
        await engine.muteLocalVideoStream(false);

        await engine.updateChannelMediaOptions(
          const ChannelMediaOptions(
            publishScreenCaptureVideo: true,
            publishScreenCaptureAudio: true,
            publishScreenTrack: true,
            publishCameraTrack: false,
            clientRoleType: ClientRoleType.clientRoleBroadcaster,
          ),
        );

        _pip.isScreenSharing.value = true;
        CustomSnackBar.showSuccess(message: "Screen sharing started");
      } catch (e) {
        debugPrint("[Screen Share Start Error] $e");
        _pip.isScreenSharing.value = false;
        CustomSnackBar.showError(message: "Could not start screen share: $e");
      }
    } else {
      try {
        await engine.stopScreenCapture();
        await engine.updateChannelMediaOptions(
          ChannelMediaOptions(
            publishScreenTrack: false,
            publishScreenCaptureVideo: false,
            publishScreenCaptureAudio: false,
            publishCameraTrack: _pip.isCameraOn.value,
            clientRoleType: ClientRoleType.clientRoleBroadcaster,
          ),
        );

        if (!_pip.isCameraOn.value) {
          await engine.muteLocalVideoStream(true);
          await engine.enableLocalVideo(false);
        }

        _pip.isScreenSharing.value = false;
        CustomSnackBar.showInfo(message: "Screen sharing stopped");
      } catch (e) {
        debugPrint("[Screen Share Stop Error] $e");
        _pip.isScreenSharing.value = false;
      }
    }
  }

  @override
  void dispose() {
    WhatsAppSupportFab.setSuppressed(false);
    _commentsScrollController.dispose();
    _participantPageController.dispose();
    super.dispose();
  }

  String _currentUserName() {
    if (Get.isRegistered<AuthService>()) {
      final name = Get.find<AuthService>().currentUser.value?.name;
      if (name != null && name.trim().isNotEmpty) return name.trim();
    }
    return "You";
  }

  String _currentUserAvatar() {
    if (Get.isRegistered<AuthService>()) {
      return Get.find<AuthService>().currentUser.value?.profileImage ?? "";
    }
    return "";
  }

  bool get _hasPinnedStage {
    if (_pip.isScreenSharing.value) return true;
    return !_isUnpinned;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _minimizeToPip();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF131314),
        body: SafeArea(
          child: Obx(() {
            final hostUid = _pip.hostRemoteUid.value;
            final remoteUids = _pip.remoteUids.toList();
            final ch = _pip.channelName.value.isNotEmpty
                ? _pip.channelName.value
                : widget.webinar.agoraChannel;

            if (_pinnedRemoteUid != null && !remoteUids.contains(_pinnedRemoteUid)) {
              _pinnedRemoteUid = null;
            }

            final int? activeTopUid = _isLocalPinned ? null : (_pinnedRemoteUid ?? hostUid);
            final secondaryRemoteUids = _isLocalPinned
                ? remoteUids
                : remoteUids.where((id) => id != activeTopUid).toList();
            final bool showFloatingSelfView =
                (1 + remoteUids.length) > 4 && !_isLocalPinned;

            if (_pip.isInSystemPipMode.value) {
              final isLocalMicOn = _pip.isMicOn.value;
              final isLocalSpeaking = isLocalMicOn && _pip.isLocalSpeaking.value;
              return Stack(
                fit: StackFit.expand,
                children: [
                  _buildMainStageTile(ch, hostUid, activeTopUid),
                  if (!_isLocalPinned)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 42,
                        height: 56,
                        decoration: BoxDecoration(
                          color: const Color(0xFF28292C),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isLocalSpeaking
                                ? const Color(0xFF8AB4F8)
                                : Colors.white30,
                            width: isLocalSpeaking ? 1.8 : 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: isLocalSpeaking
                                  ? const Color(0xFF8AB4F8).withValues(alpha: 0.4)
                                  : Colors.black.withValues(alpha: 0.45),
                              blurRadius: isLocalSpeaking ? 8 : 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(7),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (_pip.isCameraOn.value && _pip.engine != null)
                                AgoraVideoView(
                                  controller: VideoViewController(
                                    rtcEngine: _pip.engine!,
                                    canvas: const VideoCanvas(uid: 0),
                                  ),
                                )
                              else
                                Center(
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1A73E8),
                                      shape: BoxShape.circle,
                                      border: isLocalSpeaking
                                          ? Border.all(
                                              color: const Color(0xFF8AB4F8),
                                              width: 1.5,
                                            )
                                          : null,
                                      boxShadow: isLocalSpeaking
                                          ? [
                                              BoxShadow(
                                                color: const Color(0xFF8AB4F8)
                                                    .withValues(alpha: 0.55),
                                                blurRadius: 8,
                                                spreadRadius: 1,
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: Center(
                                      child: Text(
                                        _currentUserName().isNotEmpty
                                            ? _currentUserName()[0].toUpperCase()
                                            : 'Y',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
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
                                  child: !isLocalMicOn
                                      ? const Icon(
                                          Icons.mic_off_rounded,
                                          size: 10,
                                          color: Colors.white70,
                                        )
                                      : isLocalSpeaking
                                          ? const WebinarSpeakingWaveIndicator(
                                              size: 10,
                                            )
                                          : const Icon(
                                              Icons.mic_rounded,
                                              size: 10,
                                              color: Color(0xFF34A853),
                                            ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            }

            return Column(
              children: [
                _buildGoogleMeetTopBar(),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return Stack(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                            child: _hasPinnedStage
                                ? Column(
                                    children: [
                                      Expanded(
                                        flex: _isMainExpanded ? 10 : 65,
                                        child: _buildMainStageTile(ch, hostUid, activeTopUid),
                                      ),
                                      if (!_isMainExpanded) ...[
                                        const SizedBox(height: 10),
                                        Expanded(
                                          flex: 35,
                                          child: _buildParticipantGrid(
                                            ch,
                                            hostUid,
                                            secondaryRemoteUids,
                                            includeLocalTile: !showFloatingSelfView,
                                          ),
                                        ),
                                      ],
                                    ],
                                  )
                                : _buildUnpinnedGrid(
                                    ch,
                                    hostUid,
                                    remoteUids,
                                    includeLocalTile: !showFloatingSelfView,
                                  ),
                          ),
                          if (showFloatingSelfView)
                            _buildFloatingLocalPreview(constraints),
                        ],
                      );
                    },
                  ),
                ),
                _buildGoogleMeetBottomBar(),
              ],
            );
          }),
        ),
      ),
    );
  }

  Widget _buildUnpinnedGrid(
    String channelName,
    int? hostUid,
    List<int> remoteUids, {
    bool includeLocalTile = true,
  }) {
    if (hostUid == null && _isMainExpanded) {
      return _buildWaitingHostTile();
    }
    final tiles = <Widget>[
      if (hostUid == null) _buildWaitingHostTile(),
      if (includeLocalTile) _buildLocalUserTile(),
      for (final uid in remoteUids) _buildRemoteParticipantTile(channelName, uid, hostUid),
    ];

    const int perPage = 6;
    final int pageCount = (tiles.length / perPage).ceil();
    if (_currentParticipantPage >= pageCount) {
      _currentParticipantPage = pageCount - 1;
    }

    if (tiles.length == 1) return tiles.first;
    if (tiles.length == 2) {
      return Column(
        children: [
          Expanded(child: tiles[0]),
          const SizedBox(height: 10),
          Expanded(child: tiles[1]),
        ],
      );
    }
    if (pageCount == 1) {
      return GridView.builder(
        physics: const BouncingScrollPhysics(),
        itemCount: tiles.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 0.95,
        ),
        itemBuilder: (_, i) => tiles[i],
      );
    }

    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: _participantPageController,
            physics: const BouncingScrollPhysics(),
            itemCount: pageCount,
            onPageChanged: (index) {
              setState(() => _currentParticipantPage = index);
            },
            itemBuilder: (_, pageIndex) {
              final start = pageIndex * perPage;
              final rawEnd = start + perPage;
              final end = rawEnd > tiles.length ? tiles.length : rawEnd;
              final pageTiles = tiles.sublist(start, end);
              return GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                itemCount: pageTiles.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 0.95,
                ),
                itemBuilder: (_, i) => pageTiles[i],
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        _buildPageDots(pageCount),
      ],
    );
  }

  Widget _buildWaitingHostTile({bool compact = false}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        color: const Color(0xFF202124),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildWaitingHostBackground(),
            if (compact)
              _buildTilePinButton(() {
                setState(() {
                  _isUnpinned = false;
                  _isLocalPinned = false;
                  _pinnedRemoteUid = null;
                });
              })
            else ...[
              Positioned(
                top: 10,
                right: 10,
                child: GestureDetector(
                  onTap: _openPinParticipantSheet,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.push_pin_rounded,
                      size: 17,
                      color: Color(0xFF1F1F1F),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 10,
                bottom: 10,
                child: GestureDetector(
                  onTap: () => setState(() => _isMainExpanded = !_isMainExpanded),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _isMainExpanded ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                      size: 20,
                      color: const Color(0xFF1F1F1F),
                    ),
                  ),
                ),
              ),
            ],
            Positioned(
              left: compact ? 8 : 10,
              bottom: compact ? 8 : 10,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 4 : 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.mic_off_rounded, color: Colors.white70, size: compact ? 13 : 14),
                    const SizedBox(width: 5),
                    Text(
                      _hostPillLabel(),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: compact ? 11.5 : 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGoogleMeetTopBar() {
    final speakerName = _hostDisplayName();
    final userName = _currentUserName();
    final isCamOn = _pip.isCameraOn.value;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: _minimizeToPip,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF202124),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.arrow_back_ios_new_rounded, size: 15, color: Colors.white70),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 34,
                      height: 24,
                      child: Stack(
                        children: [
                          Positioned(
                            left: 0,
                            child: _buildMiniAvatar(speakerName, widget.webinar.speaker.photo, const Color(0xFF8E24AA)),
                          ),
                          Positioned(
                            left: 12,
                            child: _buildMiniAvatar(userName, _currentUserAvatar(), const Color(0xFF1A73E8)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.webinar.title.isNotEmpty ? widget.webinar.title : "$speakerName, $userName",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEA4335),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        "LIVE",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(width: 8),

          GestureDetector(
            onTap: isCamOn ? _switchCamera : null,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF202124).withValues(alpha: isCamOn ? 1.0 : 0.55),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.cameraswitch_outlined,
                size: 18,
                color: isCamOn ? Colors.white : Colors.white24,
              ),
            ),
          ),

          const SizedBox(width: 6),

          Obx(() {
            final liveCount = 1 + _pip.remoteUids.length;
            return GestureDetector(
              onTap: _openParticipantsRosterSheet,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF202124),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(CupertinoIcons.person_2_fill, size: 13, color: Colors.white70),
                    const SizedBox(width: 4),
                    Text(
                      "$liveCount",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildMiniAvatar(String name, String imageUrl, Color fallbackBg) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : "U";
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fallbackBg,
        border: Border.all(color: const Color(0xFF202124), width: 1.5),
      ),
      child: ClipOval(
        child: imageUrl.isNotEmpty
            ? CachedNetworkImage(
                imageUrl: imageUrl,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => Center(
                  child: Text(initial, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                ),
              )
            : Center(
                child: Text(initial, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
              ),
      ),
    );
  }

  String _localDisplayName() {
    final name = _currentUserName();
    return name == "You" ? "You" : "$name (You)";
  }

  String _hostDisplayName() {
    final rosterHost = _pip.participantsData.value?.host?.name.trim() ?? '';
    if (rosterHost.isNotEmpty) return rosterHost;
    final host = widget.webinar.hostName.trim();
    if (host.isNotEmpty) return host;
    final name = widget.webinar.speaker.name.trim();
    return name.isNotEmpty ? name : "Host";
  }

  String _hostPhotoUrl() {
    final rosterPhoto = _pip.participantsData.value?.host?.photo.trim() ?? '';
    if (rosterPhoto.isNotEmpty) return rosterPhoto;
    return widget.webinar.speaker.photo;
  }

  String _hostPillLabel() {
    final name = _hostDisplayName();
    return name == "Host" ? "Host" : "$name (Host)";
  }

  String _remoteDisplayName(int uid, int? hostUid) {
    if (uid == hostUid) {
      return _hostPillLabel();
    }
    final resolved = _pip.remoteUserNames[uid]?.trim() ?? '';
    return resolved.isNotEmpty ? resolved : "Member $uid";
  }

  Widget _buildMainStageTile(String channelName, int? hostUid, int? activeTopUid) {
    final bool isCustomPinned = _isLocalPinned || (_pinnedRemoteUid != null && _pinnedRemoteUid != hostUid);

    final String topLabel = _isLocalPinned
        ? _localDisplayName()
        : (activeTopUid == null)
            ? _hostPillLabel()
            : _remoteDisplayName(activeTopUid, hostUid);

    return Obx(() {
      final bool isTopMuted = _isLocalPinned
          ? !_pip.isMicOn.value
          : (activeTopUid == null || _pip.mutedRemoteAudioUids.contains(activeTopUid));
      final bool isTopSpeaking = !isTopMuted &&
          (_isLocalPinned
              ? _pip.isLocalSpeaking.value
              : (activeTopUid != null && _pip.speakingRemoteUids.contains(activeTopUid)));

      return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: const Color(0xFF202124),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isTopSpeaking ? const Color(0xFF8AB4F8) : Colors.transparent,
          width: isTopSpeaking ? 2.4 : 0,
        ),
        boxShadow: isTopSpeaking
            ? [
                BoxShadow(
                  color: const Color(0xFF8AB4F8).withValues(alpha: 0.35),
                  blurRadius: 12,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildMainVideoContent(channelName, hostUid, activeTopUid),

            Positioned(
              top: 10,
              right: 10,
              child: GestureDetector(
                onTap: _openPinParticipantSheet,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: isCustomPinned ? const Color(0xFF8AB4F8) : Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.push_pin_rounded,
                    size: 17,
                    color: Color(0xFF1F1F1F),
                  ),
                ),
              ),
            ),

            if (!_pip.isScreenSharing.value)
              Positioned(
                left: 10,
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.62),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildMicOrSpeakingIcon(isTopMuted, isTopSpeaking),
                      const SizedBox(width: 6),
                      Text(
                        topLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            Positioned(
              right: 10,
              bottom: 10,
              child: GestureDetector(
                onTap: () => setState(() => _isMainExpanded = !_isMainExpanded),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isMainExpanded ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                    size: 20,
                    color: const Color(0xFF1F1F1F),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    });
  }

  Widget _buildParticipantGrid(
    String channelName,
    int? hostUid,
    List<int> secondaryRemoteUids, {
    bool includeLocalTile = true,
  }) {
    final tiles = <Widget>[
      if (hostUid == null && (_isLocalPinned || _pip.isScreenSharing.value || _pinnedRemoteUid != null))
        _buildWaitingHostTile(compact: true),
      if (!_isLocalPinned && includeLocalTile) _buildLocalUserTile(),
      for (final uid in secondaryRemoteUids) _buildRemoteParticipantTile(channelName, uid, hostUid),
    ];

    if (tiles.isEmpty) {
      return const SizedBox.shrink();
    }

    if (tiles.length <= 3) {
      return _buildParticipantRow(tiles, fillEmptySlots: false);
    }

    final int pageCount = (tiles.length / 3).ceil();
    if (_currentParticipantPage >= pageCount) {
      _currentParticipantPage = pageCount - 1;
    }

    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: _participantPageController,
            physics: const BouncingScrollPhysics(),
            itemCount: pageCount,
            onPageChanged: (index) {
              setState(() => _currentParticipantPage = index);
            },
            itemBuilder: (_, pageIndex) {
              final start = pageIndex * 3;
              final rawEnd = start + 3;
              final end = rawEnd > tiles.length ? tiles.length : rawEnd;
              final pageTiles = tiles.sublist(start, end);
              return _buildParticipantRow(pageTiles, fillEmptySlots: true);
            },
          ),
        ),
        const SizedBox(height: 8),
        _buildPageDots(pageCount),
      ],
    );
  }

  Widget _buildParticipantRow(List<Widget> rowTiles, {required bool fillEmptySlots}) {
    final children = <Widget>[];
    final slotCount = fillEmptySlots ? 3 : rowTiles.length;

    for (int i = 0; i < slotCount; i++) {
      if (i > 0) children.add(const SizedBox(width: 8));
      children.add(
        Expanded(
          child: i < rowTiles.length ? rowTiles[i] : const SizedBox.shrink(),
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _buildPageDots(int pageCount) {
    const int maxDots = 7;
    int start = 0;
    int end = pageCount;

    if (pageCount > maxDots) {
      start = _currentParticipantPage - (maxDots ~/ 2);
      if (start < 0) start = 0;
      end = start + maxDots;
      if (end > pageCount) {
        end = pageCount;
        start = end - maxDots;
      }
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (int i = start; i < end; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == _currentParticipantPage ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == _currentParticipantPage ? const Color(0xFF8AB4F8) : Colors.white30,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        if (pageCount > maxDots) ...[
          const SizedBox(width: 6),
          Text(
            "${_currentParticipantPage + 1}/$pageCount",
            style: const TextStyle(color: Colors.white54, fontSize: 10.5, fontWeight: FontWeight.w500),
          ),
        ],
      ],
    );
  }

  Widget _buildAvatarPlaceholder(String name, String imageUrl, Color fallbackBg,
      {double size = 64, bool isSpeaking = false}) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : "U";
    return Container(
      color: const Color(0xFF28292C),
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: fallbackBg,
            shape: BoxShape.circle,
            border: isSpeaking
                ? Border.all(color: const Color(0xFF8AB4F8), width: 2.5)
                : null,
            boxShadow: isSpeaking
                ? [
                    BoxShadow(
                      color: const Color(0xFF8AB4F8).withValues(alpha: 0.5),
                      blurRadius: 14,
                      spreadRadius: 2,
                    ),
                  ]
                : null,
          ),
          child: ClipOval(
            child: imageUrl.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => Center(
                      child: Text(
                        initial,
                        style: TextStyle(color: Colors.white, fontSize: size * 0.38, fontWeight: FontWeight.w600),
                      ),
                    ),
                  )
                : Center(
                    child: Text(
                      initial,
                      style: TextStyle(color: Colors.white, fontSize: size * 0.38, fontWeight: FontWeight.w600),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildTilePinButton(VoidCallback onTap) {
    return Positioned(
      top: 8,
      right: 8,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.52),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.push_pin_outlined, size: 15, color: Colors.white),
        ),
      ),
    );
  }

  Widget _buildFloatingLocalPreview(BoxConstraints area) {
    const double cardW = 96;
    const double cardH = 136;
    final double maxX = (area.maxWidth - cardW - 10).clamp(10.0, area.maxWidth);
    final double maxY = (area.maxHeight - cardH - 10).clamp(10.0, area.maxHeight);

    final Offset pos = _floatingSelfOffset ?? Offset(maxX, maxY);
    final double left = pos.dx.clamp(10.0, maxX);
    final double top = pos.dy.clamp(10.0, maxY);

    final engine = _pip.engine;
    final isCamOn = _pip.isCameraOn.value;
    final isMicOn = _pip.isMicOn.value;
    final isSpeaking = isMicOn && _pip.isLocalSpeaking.value;
    final name = _currentUserName();
    final avatarUrl = _currentUserAvatar();

    return Positioned(
      left: left,
      top: top,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            final current = _floatingSelfOffset ?? Offset(left, top);
            final next = current + details.delta;
            _floatingSelfOffset = Offset(
              next.dx.clamp(10.0, maxX),
              next.dy.clamp(10.0, maxY),
            );
          });
        },
        onTap: () {
          setState(() {
            _isUnpinned = false;
            _isLocalPinned = true;
            _pinnedRemoteUid = null;
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: cardW,
          height: cardH,
          decoration: BoxDecoration(
            color: const Color(0xFF28292C),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSpeaking ? const Color(0xFF8AB4F8) : Colors.white24,
              width: isSpeaking ? 2.0 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: isSpeaking
                    ? const Color(0xFF8AB4F8).withValues(alpha: 0.35)
                    : Colors.black.withValues(alpha: 0.55),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (isCamOn && engine != null)
                  AgoraVideoView(
                    controller: VideoViewController(
                      rtcEngine: engine,
                      canvas: const VideoCanvas(uid: 0),
                    ),
                  )
                else
                  _buildAvatarPlaceholder(
                    name,
                    avatarUrl,
                    const Color(0xFF1A73E8),
                    size: 34,
                    isSpeaking: isSpeaking,
                  ),
                Positioned(
                  left: 6,
                  right: 6,
                  bottom: 6,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.62),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildMicOrSpeakingIcon(!isMicOn, isSpeaking),
                          const SizedBox(width: 4),
                          const Text(
                            "You",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLocalUserTile() {
    final avatarUrl = _currentUserAvatar();
    final name = _currentUserName();
    final engine = _pip.engine;

    return Obx(() {
      final isCamOn = _pip.isCameraOn.value;
      final isMicOn = _pip.isMicOn.value;
      final isSpeaking = isMicOn && _pip.isLocalSpeaking.value;

      return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: const Color(0xFF28292C),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isSpeaking ? const Color(0xFF8AB4F8) : Colors.transparent,
          width: isSpeaking ? 2.2 : 0,
        ),
        boxShadow: isSpeaking
            ? [
                BoxShadow(
                  color: const Color(0xFF8AB4F8).withValues(alpha: 0.35),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (isCamOn && engine != null)
              AgoraVideoView(
                controller: VideoViewController(
                  rtcEngine: engine,
                  canvas: const VideoCanvas(uid: 0),
                ),
              )
            else
              _buildAvatarPlaceholder(
                name,
                avatarUrl,
                const Color(0xFF1A73E8),
                size: 48,
                isSpeaking: isSpeaking,
              ),

            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildMicOrSpeakingIcon(!isMicOn, isSpeaking),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          _localDisplayName(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _buildTilePinButton(() {
              setState(() {
                _isUnpinned = false;
                _isLocalPinned = true;
                _pinnedRemoteUid = null;
              });
            }),
          ],
        ),
      ),
    );
    });
  }

  Widget _buildRemoteParticipantTile(String channelName, int uid, int? hostUid) {
    final tileLabel = _remoteDisplayName(uid, hostUid);
    final avatarName = uid == hostUid ? _hostDisplayName() : tileLabel;
    final avatarPhoto = uid == hostUid
        ? _hostPhotoUrl()
        : (_pip.remoteUserPhotos[uid] ?? "");
    final engine = _pip.engine;

    return Obx(() {
      final isMuted = _pip.mutedRemoteAudioUids.contains(uid);
      final isSpeaking = !isMuted && _pip.speakingRemoteUids.contains(uid);

      return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: const Color(0xFF28292C),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isSpeaking ? const Color(0xFF8AB4F8) : Colors.transparent,
          width: isSpeaking ? 2.2 : 0,
        ),
        boxShadow: isSpeaking
            ? [
                BoxShadow(
                  color: const Color(0xFF8AB4F8).withValues(alpha: 0.35),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (engine != null && _pip.activeRemoteVideoUids.contains(uid))
              AgoraVideoView(
                controller: VideoViewController.remote(
                  rtcEngine: engine,
                  canvas: VideoCanvas(uid: uid),
                  connection: RtcConnection(channelId: channelName),
                ),
              )
            else
              _buildAvatarPlaceholder(
                avatarName,
                avatarPhoto,
                const Color(0xFF8E24AA),
                size: 48,
                isSpeaking: isSpeaking,
              ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildMicOrSpeakingIcon(isMuted, isSpeaking),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          tileLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _buildTilePinButton(() {
              setState(() {
                _isUnpinned = false;
                _isLocalPinned = false;
                _pinnedRemoteUid = uid;
              });
            }),
          ],
        ),
      ),
    );
    });
  }

  void _openMoreOptionsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Obx(() {
          final isSharing = _pip.isScreenSharing.value;
          return Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            decoration: const BoxDecoration(
              color: Color(0xFF202124),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 16),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 3,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.05,
                    children: [
                      _buildMoreOptionTile(
                        icon: isSharing ? Icons.stop_screen_share_rounded : Icons.screen_share_rounded,
                        label: isSharing ? "Stop Share" : "Share Screen",
                        isActive: isSharing,
                        isDisabled: !_pip.allowScreenShare.value,
                        onTap: _pip.allowScreenShare.value
                            ? () {
                                Navigator.pop(sheetCtx);
                                _toggleScreenShare();
                              }
                            : null,
                      ),
                      _buildMoreOptionTile(
                        icon: CupertinoIcons.chat_bubble_2_fill,
                        label: "In-Call Chat",
                        isActive: false,
                        badgeCount:
                            (controller.chatMessages.length - _seenChatCount.value)
                                .clamp(0, 999),
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          _openChatBottomSheet();
                        },
                      ),
                      _buildMoreOptionTile(
                        icon: Icons.picture_in_picture_alt_rounded,
                        label: "Minimize (PiP)",
                        isActive: false,
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          _minimizeToPip();
                        },
                      ),
                      _buildMoreOptionTile(
                        icon: Icons.refresh_rounded,
                        label: "Reconnect",
                        isActive: false,
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          _pip.endSession(silent: true).then((_) {
                            _pip.startOrAttachSession(widget.webinar);
                          });
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        });
      },
    );
  }

  Widget _buildMoreOptionTile({
    required IconData icon,
    required String label,
    required bool isActive,
    bool isDisabled = false,
    int badgeCount = 0,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: isDisabled ? null : onTap,
      child: Opacity(
        opacity: isDisabled ? 0.38 : 1.0,
        child: Container(
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFF8AB4F8).withValues(alpha: 0.18) : const Color(0xFF28292C),
          borderRadius: BorderRadius.circular(16),
          border: isActive ? Border.all(color: const Color(0xFF8AB4F8), width: 1) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(icon, color: isActive ? const Color(0xFF8AB4F8) : Colors.white, size: 24),
                if (badgeCount > 0)
                  Positioned(
                    top: -6,
                    right: -10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFF8AB4F8),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        badgeCount > 99 ? "99+" : "$badgeCount",
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isActive ? const Color(0xFF8AB4F8) : Colors.white70,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildGoogleMeetBottomBar() {
    final isCamOn = _pip.isCameraOn.value;
    final isMicOn = _pip.isMicOn.value;
    final isSharing = _pip.isScreenSharing.value;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF28292C),
          borderRadius: BorderRadius.circular(36),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Obx(() {
              final canCam = _pip.allowCamera.value;
              return _buildMeetPillButton(
                icon: isCamOn ? Icons.videocam_rounded : Icons.videocam_off_rounded,
                isOff: !isCamOn,
                isActive: isCamOn,
                isDisabled: !canCam,
                onTap: canCam ? _toggleCamera : null,
              );
            }),
            Obx(() {
              final canMic = _pip.allowMic.value;
              return _buildMeetPillButton(
                icon: isMicOn ? Icons.mic_rounded : Icons.mic_off_rounded,
                isOff: !isMicOn,
                isActive: isMicOn,
                isDisabled: !canMic,
                onTap: canMic ? _toggleMic : null,
              );
            }),
            Obx(() {
              final route = _pip.audioRoute.value;
              final hasWired = _pip.hasWiredHeadset.value;
              IconData audioIcon = Icons.volume_up_rounded;
              if (route == 'off') {
                audioIcon = Icons.volume_off_rounded;
              } else if (route == 'bluetooth') {
                audioIcon = Icons.bluetooth_audio_rounded;
              } else if (route == 'earpiece') {
                audioIcon = hasWired
                    ? Icons.headphones_rounded
                    : Icons.phone_in_talk_rounded;
              }
              return _buildMeetCircleButton(
                icon: audioIcon,
                isActive: route == 'off',
                activeColor: const Color(0xFFF2B8B5),
                activeIconColor: const Color(0xFF601410),
                onTap: _openAudioRouteSheet,
              );
            }),
            _buildMeetCircleButton(
              icon: Icons.more_vert_rounded,
              isActive: isSharing,
              activeColor: const Color(0xFF8AB4F8),
              activeIconColor: const Color(0xFF0F172A),
              onTap: _openMoreOptionsSheet,
            ),
            GestureDetector(
              onTap: _endCallAndExit,
              child: Container(
                width: 60,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFEA4335),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Icon(
                  Icons.call_end_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMeetPillButton({
    required IconData icon,
    required bool isOff,
    required bool isActive,
    bool isDisabled = false,
    VoidCallback? onTap,
  }) {
    final bgColor = isDisabled
        ? const Color(0xFF3C4043)
        : isOff
            ? const Color(0xFFF2B8B5)
            : const Color(0xFF3C4043);
    final iconColor = isDisabled
        ? Colors.white38
        : isOff
            ? const Color(0xFF601410)
            : Colors.white;

    return GestureDetector(
      onTap: isDisabled ? null : onTap,
      child: Opacity(
        opacity: isDisabled ? 0.5 : 1.0,
        child: Container(
          width: 54,
          height: 46,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
      ),
    );
  }

  Widget _buildMeetCircleButton({
    required IconData icon,
    bool isActive = false,
    Color activeColor = const Color(0xFF8AB4F8),
    Color activeIconColor = Colors.white,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: isActive ? activeColor : const Color(0xFF3C4043),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          color: isActive ? activeIconColor : Colors.white,
          size: 21,
        ),
      ),
    );
  }

  void _openChatBottomSheet() {
    _isChatSheetOpen = true;
    _seenChatCount.value = controller.chatMessages.length;
    controller.fetchWebinarComments(widget.webinar.id, isRefresh: true).then((_) {
      if (_isChatSheetOpen) {
        _seenChatCount.value = controller.chatMessages.length;
      }
    });
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom),
          child: Container(
            height: MediaQuery.of(context).size.height * 0.65,
            decoration: const BoxDecoration(
              color: Color(0xFF202124),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Obx(() {
                  final chatCount = controller.chatMessages.length;
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                    child: Row(
                      children: [
                        const Icon(CupertinoIcons.chat_bubble_2_fill, size: 17, color: Color(0xFF8AB4F8)),
                        const SizedBox(width: 8),
                        const Text(
                          "In-Call Messages",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (chatCount > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white12,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              "$chatCount",
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                        const Spacer(),
                        GestureDetector(
                          onTap: () => controller.fetchWebinarComments(widget.webinar.id, isRefresh: true),
                          child: Row(
                            children: [
                              if (controller.isLoadingComments.value)
                                const SizedBox(
                                  width: 13,
                                  height: 13,
                                  child: CupertinoActivityIndicator(radius: 6, color: Colors.white70),
                                )
                              else
                                const Icon(Icons.refresh_rounded, size: 16, color: Colors.white70),
                              const SizedBox(width: 4),
                              const Text("Refresh", style: TextStyle(color: Colors.white70, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const Divider(height: 1, color: Colors.white12),
                Expanded(
                  child: RefreshIndicator(
                    color: const Color(0xFF8AB4F8),
                    backgroundColor: const Color(0xFF28292C),
                    onRefresh: () => controller.fetchWebinarComments(widget.webinar.id, isRefresh: true),
                    child: Obx(() {
                      if (controller.isLoadingComments.value && controller.chatMessages.isEmpty) {
                        return const Center(child: CupertinoActivityIndicator(color: Colors.white));
                      }
                      final list = controller.chatMessages;
                      if (list.isEmpty) {
                        return ListView(
                          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                          children: const [
                            SizedBox(height: 80),
                            Center(
                              child: Column(
                                children: [
                                  Icon(Icons.chat_bubble_outline_rounded, size: 36, color: Colors.white38),
                                  SizedBox(height: 10),
                                  Text("No messages yet", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                                  SizedBox(height: 4),
                                  Text(
                                    "Messages can only be seen by people in the call.",
                                    style: TextStyle(color: Colors.white38, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }

                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (_commentsScrollController.hasClients) {
                          _commentsScrollController.animateTo(
                            _commentsScrollController.position.maxScrollExtent,
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOut,
                          );
                        }
                      });

                      return ListView.separated(
                        controller: _commentsScrollController,
                        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (_, index) => _buildMessageItem(list[index]),
                      );
                    }),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: const BoxDecoration(
                    color: Color(0xFF28292C),
                    border: Border(top: BorderSide(color: Colors.white12)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFF3C4043),
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: TextField(
                              controller: controller.chatInputController,
                              style: const TextStyle(fontSize: 13.5, color: Colors.white),
                              decoration: const InputDecoration(
                                hintText: "Send a message",
                                hintStyle: TextStyle(fontSize: 13, color: Colors.white54),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                filled: false,
                                contentPadding: EdgeInsets.symmetric(vertical: 11),
                              ),
                              onSubmitted: (text) {
                                if (text.trim().isNotEmpty) {
                                  controller.sendLiveMessage(widget.webinar.id, text);
                                }
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Obx(() {
                          final isPosting = controller.isPostingComment.value;
                          return GestureDetector(
                            onTap: isPosting
                                ? null
                                : () => controller.sendLiveMessage(
                                      widget.webinar.id,
                                      controller.chatInputController.text,
                                    ),
                            child: Container(
                              padding: const EdgeInsets.all(11),
                              decoration: const BoxDecoration(
                                color: Color(0xFF8AB4F8),
                                shape: BoxShape.circle,
                              ),
                              child: isPosting
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CupertinoActivityIndicator(color: Color(0xFF0F172A), radius: 7),
                                    )
                                  : const Icon(Icons.send_rounded, size: 17, color: Color(0xFF0F172A)),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(() {
      _isChatSheetOpen = false;
      _seenChatCount.value = controller.chatMessages.length;
    });
  }

  void _openPinParticipantSheet() {
    final hostUid = _pip.hostRemoteUid.value;
    final remoteUids = _pip.remoteUids.toList();
    final speakerName = _hostDisplayName();
    final activeTopUid = _isLocalPinned ? null : (_pinnedRemoteUid ?? hostUid);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          decoration: const BoxDecoration(
            color: Color(0xFF202124),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Row(
                  children: [
                    Icon(Icons.push_pin_rounded, color: Color(0xFF8AB4F8), size: 18),
                    SizedBox(width: 8),
                    Text(
                      "Pin to Main Screen",
                      style: TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(height: 1, color: Colors.white12),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.4),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      _buildPinOptionTile(
                        title: "Unpin (Grid View)",
                        isSelected: !_hasPinnedStage,
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          setState(() {
                            _isUnpinned = true;
                            _isLocalPinned = false;
                            _pinnedRemoteUid = null;
                          });
                        },
                      ),
                      if (hostUid != null)
                        _buildPinOptionTile(
                          title: "$speakerName (Host • Default)",
                          isSelected: _hasPinnedStage && !_isLocalPinned && (_pinnedRemoteUid == null || _pinnedRemoteUid == hostUid),
                          onTap: () {
                            Navigator.pop(sheetCtx);
                            setState(() {
                              _isUnpinned = false;
                              _isLocalPinned = false;
                              _pinnedRemoteUid = null;
                            });
                          },
                        ),
                      _buildPinOptionTile(
                        title: _localDisplayName(),
                        isSelected: _hasPinnedStage && _isLocalPinned,
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          setState(() {
                            _isUnpinned = false;
                            _isLocalPinned = true;
                            _pinnedRemoteUid = null;
                          });
                        },
                      ),
                      for (final uid in remoteUids.where((id) => id != hostUid))
                        _buildPinOptionTile(
                          title: _remoteDisplayName(uid, hostUid),
                          isSelected: _hasPinnedStage && !_isLocalPinned && activeTopUid == uid,
                          onTap: () {
                            Navigator.pop(sheetCtx);
                            setState(() {
                              _isUnpinned = false;
                              _isLocalPinned = false;
                              _pinnedRemoteUid = uid;
                            });
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPinOptionTile({
    required String title,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      leading: Icon(
        isSelected ? Icons.push_pin_rounded : Icons.push_pin_outlined,
        color: isSelected ? const Color(0xFF8AB4F8) : Colors.white54,
        size: 20,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: isSelected ? const Color(0xFF8AB4F8) : Colors.white,
          fontSize: 14,
          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      trailing: isSelected
          ? const Icon(Icons.check_circle_rounded, color: Color(0xFF8AB4F8), size: 20)
          : null,
    );
  }

  Widget _buildMainVideoContent(String channelName, int? hostUid, int? activeTopUid) {
    final engine = _pip.engine;
    if (_pip.isScreenSharing.value) {
      return _buildScreenSharingLocalBanner();
    }
    if (_isLocalPinned) {
      if (_pip.isCameraOn.value && engine != null) {
        return AgoraVideoView(
          controller: VideoViewController(
            rtcEngine: engine,
            canvas: const VideoCanvas(uid: 0),
          ),
        );
      }
      return _buildAvatarPlaceholder(
        _currentUserName(),
        _currentUserAvatar(),
        const Color(0xFF1A73E8),
        size: 76,
      );
    }
    if (engine != null && activeTopUid != null) {
      if (_pip.activeRemoteVideoUids.contains(activeTopUid)) {
        return AgoraVideoView(
          controller: VideoViewController.remote(
            rtcEngine: engine,
            canvas: VideoCanvas(uid: activeTopUid),
            connection: RtcConnection(channelId: channelName),
          ),
        );
      }
      final displayName = activeTopUid == hostUid
          ? _hostDisplayName()
          : _remoteDisplayName(activeTopUid, hostUid);
      final displayPhoto = activeTopUid == hostUid
          ? _hostPhotoUrl()
          : (_pip.remoteUserPhotos[activeTopUid] ?? "");
      return _buildAvatarPlaceholder(
        displayName,
        displayPhoto,
        const Color(0xFF8E24AA),
        size: 76,
      );
    }
    return _buildWaitingHostBackground();
  }

  Widget _buildWaitingHostBackground() {
    return Stack(
      fit: StackFit.expand,
      children: [
        CachedNetworkImage(
          imageUrl: widget.webinar.videoThumbnailUrl,
          fit: BoxFit.cover,
          errorWidget: (_, __, ___) => Container(
            color: const Color(0xFF202124),
            child: const Center(
              child: Icon(Icons.videocam_rounded, size: 54, color: Colors.white24),
            ),
          ),
        ),
        Container(color: Colors.black.withValues(alpha: 0.62)),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_pip.isJoining.value) ...[
                  const CupertinoActivityIndicator(color: Colors.white, radius: 13),
                  const SizedBox(height: 12),
                ] else if (_pip.joinTokenFailed.value) ...[
                  const Icon(Icons.info_outline_rounded, color: Color(0xFFFBBF24), size: 30),
                  const SizedBox(height: 10),
                ] else ...[
                  const Icon(Icons.live_tv_rounded, color: Colors.white70, size: 32),
                  const SizedBox(height: 10),
                ],
                Text(
                  _pip.streamStatusText.value,
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
                  textAlign: TextAlign.center,
                ),
                if (_pip.joinTokenFailed.value) ...[
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: () => _pip.startOrAttachSession(widget.webinar),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF8AB4F8),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.refresh_rounded, size: 15, color: Color(0xFF0F172A)),
                          SizedBox(width: 5),
                          Text(
                            "Retry Join",
                            style: TextStyle(color: Color(0xFF0F172A), fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildScreenSharingLocalBanner() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1A1C1E), Color(0xFF28292C)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF8AB4F8).withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF8AB4F8).withValues(alpha: 0.4), width: 2),
              ),
              child: const Icon(Icons.screen_share_rounded, color: Color(0xFF8AB4F8), size: 34),
            ),
            const SizedBox(height: 10),
            const Text(
              "You are presenting to everyone",
              style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            const Text(
              "Participants can see your screen in real time",
              style: TextStyle(color: Colors.white60, fontSize: 12),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _toggleScreenShare,
              icon: const Icon(Icons.stop_screen_share_rounded, size: 16, color: Colors.white),
              label: const Text("Stop Presenting", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12.5)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEA4335),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                elevation: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageItem(WebinarChatMessage msg) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 15,
          backgroundColor: const Color(0xFF3C4043),
          backgroundImage: msg.userAvatar.isNotEmpty ? NetworkImage(msg.userAvatar) : null,
          child: msg.userAvatar.isEmpty
              ? Text(
                  msg.userName.isNotEmpty ? msg.userName[0].toUpperCase() : "U",
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                )
              : null,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        msg.userName,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
                      ),
                      if (msg.isQuestion) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFBBF24).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            "Q",
                            style: TextStyle(color: Color(0xFFFBBF24), fontSize: 8.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(msg.time, style: const TextStyle(fontSize: 10.5, color: Colors.white38)),
                ],
              ),
              const SizedBox(height: 3),
              Text(msg.message, style: const TextStyle(fontSize: 12.5, color: Colors.white70, height: 1.35)),
            ],
          ),
        ),
      ],
    );
  }

  void _openParticipantsRosterSheet() {
    _pip.fetchParticipants(widget.webinar.id);
    Get.bottomSheet(
      Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.7,
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        decoration: const BoxDecoration(
          color: Color(0xFF1F2023),
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Obx(() {
          final roster = _pip.participantsData.value;
          final host = roster?.host;
          final members = roster?.members ?? const [];
          final totalCount = roster != null && roster.total > 0
              ? roster.total
              : (1 + members.length);

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(CupertinoIcons.person_2_fill, color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    "Participants ($totalCount)",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  if (roster != null)
                    Text(
                      "${roster.joinedCount} joined",
                      style: const TextStyle(
                        color: Color(0xFF34A853),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    _buildRosterRow(
                      name: host != null && host.name.isNotEmpty
                          ? "${host.name} (Host)"
                          : _hostPillLabel(),
                      photo: host?.photo ?? _hostPhotoUrl(),
                      isLive: host?.isLive ?? (_pip.hostRemoteUid.value != null),
                      badgeText: "Host",
                      avatarColor: const Color(0xFF8E24AA),
                    ),
                    const Divider(color: Colors.white12, height: 18),
                    for (final m in members) ...[
                      _buildRosterRow(
                        name: m.name.isNotEmpty ? m.name : "Member ${m.id}",
                        photo: m.photo,
                        isLive: m.isLive,
                        isLeft: !m.isLive,
                        badgeText: m.isLive ? "Joined" : "Left",
                        avatarColor: const Color(0xFF1A73E8),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ],
          );
        }),
      ),
      isScrollControlled: true,
    );
  }

  Widget _buildRosterRow({
    required String name,
    required String photo,
    required bool isLive,
    bool isLeft = false,
    required String badgeText,
    required Color avatarColor,
  }) {
    return Row(
      children: [
        _buildMiniAvatar(name, photo, avatarColor),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: isLive
                ? const Color(0xFF34A853).withValues(alpha: 0.18)
                : (isLeft
                    ? const Color(0xFFEA4335).withValues(alpha: 0.18)
                    : Colors.white10),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            badgeText,
            style: TextStyle(
              color: isLive
                  ? const Color(0xFF81C995)
                  : (isLeft ? const Color(0xFFF28B82) : Colors.white54),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMicOrSpeakingIcon(bool isMuted, bool isSpeaking) {
    if (isMuted) {
      return const Icon(Icons.mic_off_rounded, size: 13, color: Colors.white70);
    }
    if (isSpeaking) {
      return const _SpeakingWaveIndicator();
    }
    return const Icon(Icons.mic_rounded, size: 13, color: Color(0xFF34A853));
  }
}

class _SpeakingWaveIndicator extends StatefulWidget {
  const _SpeakingWaveIndicator();

  @override
  State<_SpeakingWaveIndicator> createState() => _SpeakingWaveIndicatorState();
}

class _SpeakingWaveIndicatorState extends State<_SpeakingWaveIndicator>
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
    return AnimatedBuilder(
      animation: _animController,
      builder: (context, _) {
        final t = _animController.value;
        final h1 = 4.0 + (t * 8.0);
        final h2 = 12.0 - (t * 6.0);
        final h3 = 6.0 + (t * 6.0);
        return SizedBox(
          width: 14,
          height: 14,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _bar(h1),
              _bar(h2),
              _bar(h3),
            ],
          ),
        );
      },
    );
  }

  Widget _bar(double height) {
    return Container(
      width: 2.5,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF8AB4F8),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
