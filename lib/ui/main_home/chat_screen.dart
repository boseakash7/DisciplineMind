import 'dart:async';
import 'dart:io';

import 'package:discipline_mind/common/app_colors.dart';
import 'package:discipline_mind/common/common.dart';
import 'package:discipline_mind/services/api/api_config.dart';
import 'package:discipline_mind/controller/chat_controller.dart';
import 'package:discipline_mind/controller/mct_plan_notification_controller.dart';
import 'package:discipline_mind/controller/trading_process_controller.dart';
import 'package:discipline_mind/model/chat_message_model.dart';
import 'package:discipline_mind/services/notification/notification_handler.dart';
import 'package:discipline_mind/ui/main_home/trade_process.dart';
import 'package:discipline_mind/ui/main_home/dmt_score_screen.dart';
import 'package:discipline_mind/ui/widgets/ai_waiting_status_bubble.dart';
import 'package:discipline_mind/ui/widgets/app_motion.dart';
import 'package:discipline_mind/ui/widgets/app_toast.dart';
import 'package:discipline_mind/ui/widgets/audio_wave_visualizer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:discipline_mind/services/native_app_block_service.dart';
import 'package:discipline_mind/services/trading_block_bootstrap.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.onMonkkTap, this.isActive = true});

  final VoidCallback? onMonkkTap;

  /// True when this tab is selected in `MainHomeScreen` bottom nav.
  final bool isActive;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  static const int _maxVoiceRecordingSeconds = 20;

  late final ChatController _chatController;
  final NativeAppBlockService _blockService = NativeAppBlockService();
  bool _overlayGranted = false;
  bool _usageGranted = false;
  bool _isCheckingPermissions = true;
  bool _hideMindControlGateTemporary = false;
  bool _mindControlPromptDeclined = false;

  static const String _mindControlPromptDeclinedKey =
      'mind_control_prompt_declined_';

  final _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  /// True only while a scroll-to-first-unread is pending.
  ///
  /// The target row scrolls itself into view via [_ScrollIntoViewOnce]. A
  /// GlobalKey must not be used here: this list is lazy and reorderable, so
  /// the key would briefly belong to two elements and trip
  /// "Duplicate GlobalKey" / "_elements.contains(element)" assertions.
  bool _awaitingFirstNewScroll = false;
  int _lastMessageCount = 0;
  final Set<String> _revealedUnreadMessageIds = <String>{};

  /// One timer for a whole burst of unread messages, so the feed shows a
  /// single typing indicator rather than one per message.
  Timer? _unreadBurstTimer;

  /// A page of older messages is in flight. Doubles as the re-entrancy guard
  /// and as the top spinner's source, so showing the spinner does not rebuild
  /// the feed.
  final ValueNotifier<bool> _loadingOlder = ValueNotifier<bool>(false);
  bool _suppressAutoBottomScroll = false;
  bool _skipNextAutoBottomScroll = false;
  bool _didInitialBottomSnap = false;
  bool _typingScrollPending = false;
  DateTime? _lastTypingScrollAt;
  String _previousFirstMessageId = '';
  String _previousLastMessageId = '';
  final Set<String> _openedTradingAppMessageIds = <String>{};
  final Set<String> _actionTakenMessageIds = <String>{};
  final Set<String> _actionTakenTradeIds = <String>{};
  final Set<String> _animatedResponseKeys = <String>{};
  final Set<String> _completedResponseKeys = <String>{};

  /// Trade cards whose live price has already been refreshed for this visit.
  ///
  /// Cleared every time the chat is opened, re-selected or resumed, so a card
  /// that is on screen refreshes once per visit instead of once per app run —
  /// the user always sees a current price when they open the chat — and never
  /// on every rebuild.
  final Set<String> _livePriceFetchedKeys = <String>{};

  /// Trade cards whose refresh icon the user tapped and whose fetch is still
  /// in flight. Only these show the spinner — a background refresh must not.
  final Set<String> _manualLivePriceRefreshKeys = <String>{};

  /// Button label once the trade has been added to the watchlist
  /// (`action_taken` is set).
  static const String _watchlistAddedLabel = 'ADDED TO WATCHLIST';

  /// Instruction shown above the button before the user answers.
  static const String _watchlistPrompt =
      'I have copied the Trade, you just Add this Trade to your Watchlist.';

  /// Instruction shown after the user answers NO.
  static const String _watchlistDeclinedPrompt =
      'I have enabled ADD TO WATCHLIST button.\n\n'
      'Follow the suggested steps to experience the real Power of Mind '
      'Control Trading.';

  /// Buttons with an action in flight. Keyed per button so two rows in the
  /// feed never share a spinner.
  final Set<String> _busyButtonKeys = <String>{};

  /// Watchlist-flow trades whose confirmation panel is currently open.
  /// Collapsing is local-only: NO just returns to the single button.
  final Set<String> _expandedWatchlistKeys = <String>{};

  /// Watchlist-flow trades where the user answered NO at least once. Only
  /// changes the instruction text above the button; nothing is sent anywhere.
  final Set<String> _declinedWatchlistKeys = <String>{};
  Timer? _jumpToLatestTimer;
  Timer? _firstNewMessageTimer;

  /// Voice recording states.
  AudioRecorder? _audioRecorder;
  StreamSubscription<Amplitude>? _amplitudeSubscription;
  bool _isRecording = false;
  bool _hasVoiceRecording = false;
  bool _isSendingVoice = false;
  bool _isStoppingRecording = false;
  double _currentAmplitude = 0.0;
  int _recordingSeconds = 0;
  Timer? _recordingTimer;
  String? _currentRecordingPath;
  int _textSendAttempt = 0;

  /// DMT score popup staged animation shown once per message (while unread).
  final Set<String> _dmtScorePopupAnimatedIds = <String>{};

  /// Selected action in trade signal dropdowns keyed by messageId / signalId.
  final Map<String, String> _selectedSignalActions = <String, String>{};
  final Set<String> _expandedSignalDropdowns = <String>{};

  Future<void> _disposeRecorder() async {
    _recordingTimer?.cancel();
    _recordingTimer = null;
    await _amplitudeSubscription?.cancel();
    _amplitudeSubscription = null;
    if (_audioRecorder != null) {
      try {
        if (await _audioRecorder!.isRecording()) {
          await _audioRecorder!.stop();
        }
      } catch (_) {}
      try {
        await _audioRecorder!.dispose();
      } catch (_) {}
      _audioRecorder = null;
    }
  }

  Future<void> _startRecording() async {
    if (_isRecording || _hasVoiceRecording || _isSendingVoice) return;
    try {
      await _disposeRecorder();
      _audioRecorder = AudioRecorder();

      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        AppToast.showToast('Microphone permission is required to record audio');
        await _disposeRecorder();
        return;
      }
      final hasPermission = await _audioRecorder!.hasPermission();
      if (!hasPermission) {
        AppToast.showToast('Microphone permission denied');
        await _disposeRecorder();
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final path =
          '${tempDir.path}/chat_voice_${DateTime.now().millisecondsSinceEpoch}.wav';

      await _audioRecorder!.start(
        const RecordConfig(encoder: AudioEncoder.wav),
        path: path,
      );

      setState(() {
        _isRecording = true;
        _hasVoiceRecording = false;
        _isSendingVoice = false;
        _isStoppingRecording = false;
        _currentAmplitude = 0.0;
        _recordingSeconds = 0;
        _currentRecordingPath = path;
      });

      _recordingTimer?.cancel();
      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_isRecording || _isStoppingRecording) return;
        final nextSeconds = _recordingSeconds + 1;
        setState(() => _recordingSeconds = nextSeconds);
        if (nextSeconds >= _maxVoiceRecordingSeconds) {
          _stopRecording();
        }
      });

      _amplitudeSubscription?.cancel();
      _amplitudeSubscription = _audioRecorder!
          .onAmplitudeChanged(const Duration(milliseconds: 70))
          .listen((amp) {
            if (!mounted || !_isRecording) return;
            final db = amp.current;
            double norm;
            if (db <= -45.0) {
              norm = 0.0;
            } else {
              norm = ((db + 45.0) / 45.0).clamp(0.0, 1.0);
            }
            setState(() {
              _currentAmplitude = norm;
            });
          });
    } catch (e) {
      debugPrint('Error starting audio recording: $e');
      AppToast.showToast('Failed to start recording');
      await _disposeRecorder();
      if (mounted) {
        setState(() => _isRecording = false);
      }
    }
  }

  Future<void> _stopRecording() async {
    if (!_isRecording || _isStoppingRecording) return;
    _isStoppingRecording = true;
    try {
      _recordingTimer?.cancel();
      await _amplitudeSubscription?.cancel();
      _amplitudeSubscription = null;

      String? path;
      if (_audioRecorder != null) {
        try {
          path = await _audioRecorder!.stop();
        } catch (e) {
          debugPrint('Error stopping audio recorder: $e');
        }
        try {
          await _audioRecorder!.dispose();
        } catch (_) {}
        _audioRecorder = null;
      }

      final targetPath = path ?? _currentRecordingPath;
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _hasVoiceRecording = targetPath != null && targetPath.isNotEmpty;
        _isStoppingRecording = false;
        _currentRecordingPath = targetPath;
      });
      if (!_hasVoiceRecording) AppToast.showToast('No audio recorded');
    } catch (e) {
      debugPrint('Error stopping audio recording: $e');
      await _disposeRecorder();
      if (mounted) {
        setState(() {
          _isRecording = false;
          _hasVoiceRecording = false;
          _isStoppingRecording = false;
        });
        AppToast.showToast('Failed to stop recording');
      }
    }
  }

  Future<void> _deleteVoiceRecording() async {
    if ((!_hasVoiceRecording && !_isRecording) || _isStoppingRecording) return;
    final isDark = _isDark(context);
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: _dialogBg(isDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Colors.redAccent.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.redAccent,
                  size: 30,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Are you sure you wish to delete this recording?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _headlineText(isDark),
                  fontSize: 16,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('No'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                      ),
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('Yes'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (shouldDelete != true) return;
    if (_isRecording) {
      await _cancelRecording();
      return;
    }
    final targetPath = _currentRecordingPath;
    if (targetPath != null && targetPath.isNotEmpty) {
      try {
        final file = File(targetPath);
        if (await file.exists()) await file.delete();
      } catch (e) {
        debugPrint('Error deleting voice recording: $e');
      }
    }
    if (!mounted) return;
    setState(() {
      _hasVoiceRecording = false;
      _currentRecordingPath = null;
      _recordingSeconds = 0;
      _currentAmplitude = 0;
    });
  }

  Future<void> _sendVoiceRecording(ChatController controller) async {
    if (_isSendingVoice || !_hasVoiceRecording) return;
    final targetPath = _currentRecordingPath;
    if (targetPath == null || targetPath.isEmpty) {
      AppToast.showToast('No audio recorded');
      return;
    }

    setState(() => _isSendingVoice = true);
    final sendFuture = controller.sendVoiceMessage(
      targetPath,
      durationSeconds: _recordingSeconds,
    );
    _scheduleScrollToLatestAfterOutgoingMessage();
    final sent = await sendFuture;
    if (!sent) {
      try {
        final file = File(targetPath);
        if (await file.exists()) await file.delete();
      } catch (e) {
        debugPrint('Error deleting failed voice recording: $e');
      }
      if (mounted) {
        _textController.value = const TextEditingValue();
        _textController.clearComposing();
        setState(() {
          _isSendingVoice = false;
          _hasVoiceRecording = false;
          _currentRecordingPath = null;
          _recordingSeconds = 0;
          _currentAmplitude = 0;
        });
      }
      return;
    }
    try {
      final file = File(targetPath);
      if (await file.exists()) await file.delete();
    } catch (e) {
      debugPrint('Error deleting sent voice recording: $e');
    }
    if (!mounted) return;
    setState(() {
      _isSendingVoice = false;
      _hasVoiceRecording = false;
      _currentRecordingPath = null;
      _recordingSeconds = 0;
      _currentAmplitude = 0;
    });
    _scheduleScrollToBottom();
  }

  void _scheduleScrollToLatestAfterOutgoingMessage() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scheduleScrollToBottom();
    });
  }

  void _sendTextMessage(ChatController controller, String text) {
    final query = text.trim();
    if (query.isEmpty) return;
    final attempt = ++_textSendAttempt;
    _clearTextComposerIfUnchanged(query, attempt);
    controller
        .sendTextMessage(query)
        .then<void>(
          (sent) => _clearTextComposerAfterResult(query, attempt, sent),
          onError: (_, __) =>
              _clearTextComposerAfterResult(query, attempt, false),
        );
    _scheduleScrollToLatestAfterOutgoingMessage();
    _scheduleScrollToBottom();
  }

  void _clearTextComposerAfterResult(String sentText, int attempt, bool sent) {
    if (!sent) {
      _forceClearTextComposer(attempt);
      return;
    }
    _clearTextComposerIfUnchanged(sentText, attempt);
  }

  void _forceClearTextComposer(int attempt) {
    if (!mounted || attempt != _textSendAttempt) return;
    _textController.value = const TextEditingValue();
    _textController.clearComposing();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || attempt != _textSendAttempt) return;
      _textController.value = const TextEditingValue();
      _textController.clearComposing();
    });
  }

  void _clearTextComposerIfUnchanged(String sentText, int attempt) {
    if (!mounted || attempt != _textSendAttempt) return;
    if (_textController.text.trim() != sentText.trim()) return;

    void clear() {
      if (!mounted || attempt != _textSendAttempt) return;
      if (_textController.text.trim() != sentText.trim()) return;
      _textController.value = const TextEditingValue();
      _textController.clearComposing();
    }

    clear();
    WidgetsBinding.instance.addPostFrameCallback((_) => clear());
  }

  Future<void> _cancelRecording() async {
    if (!_isRecording) return;
    try {
      _recordingTimer?.cancel();
      await _amplitudeSubscription?.cancel();
      _amplitudeSubscription = null;

      String? path;
      if (_audioRecorder != null) {
        try {
          path = await _audioRecorder!.stop();
        } catch (_) {}
        try {
          await _audioRecorder!.dispose();
        } catch (_) {}
        _audioRecorder = null;
      }

      setState(() {
        _isRecording = false;
        _hasVoiceRecording = false;
        _isSendingVoice = false;
        _isStoppingRecording = false;
        _currentAmplitude = 0.0;
        _recordingSeconds = 0;
        _currentRecordingPath = null;
      });

      final targetPath = path ?? _currentRecordingPath;
      if (targetPath != null) {
        final f = File(targetPath);
        if (await f.exists()) await f.delete();
      }
    } catch (e) {
      debugPrint('Error cancelling recording: $e');
    }
  }

  // ==================== Theme-aware color helpers ====================
  // Centralised so light/dark variants stay consistent across every bubble,
  // card, dialog and input in this screen.

  bool get _isMarketOpen {
    final nowUtc = DateTime.now().toUtc();
    final istOffset = const Duration(hours: 5, minutes: 30);
    final nowIst = nowUtc.add(istOffset);

    if (nowIst.weekday == DateTime.saturday ||
        nowIst.weekday == DateTime.sunday) {
      return false;
    }

    final minutes = nowIst.hour * 60 + nowIst.minute;
    final startMinutes = 9 * 60 + 15; // 9:15 AM
    final endMinutes = 15 * 60 + 30; // 3:30 PM

    return minutes >= startMinutes && minutes <= endMinutes;
  }

  bool _enforceMindControlOnClick() {
    final processController = Get.find<TradingProcessController>();
    final process = processController.currentProcess.value;
    if (process != null && process.isMindControllActive == 0 && _isMarketOpen) {
      AppToast.showToast('Activate Mind Control Guard');
      return true;
    }
    return false;
  }

  String? _mindControlPromptStorageKey() {
    final userId =
        Common.userData.value?.payload?.id?.toString() ??
        GetStorage().read('user_id')?.toString();
    if (userId == null || userId.isEmpty) return null;
    return '$_mindControlPromptDeclinedKey$userId';
  }

  void _loadMindControlPromptState() {
    final key = _mindControlPromptStorageKey();
    if (key == null) return;

    final declined = GetStorage().read<bool>(key) ?? false;
    if (mounted && declined != _mindControlPromptDeclined) {
      setState(() => _mindControlPromptDeclined = declined);
    }
  }

  Future<void> _declineMindControlPrompt() async {
    if (mounted) {
      setState(() => _mindControlPromptDeclined = true);
    }

    final key = _mindControlPromptStorageKey();
    if (key != null) {
      await GetStorage().write(key, true);
    }
    _scheduleScrollToBottom();
  }

  bool _isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  /// Screen / scaffold background.
  Color _screenBg(bool isDark) =>
      isDark ? const Color(0xFF12151B) : AppColors.backgroundGray;

  /// Bottom input bar background.
  Color _bottomBarBg(bool isDark) =>
      isDark ? const Color(0xFF12151B) : Colors.white;

  /// Incoming (assistant) plain text bubble background.
  Color _bubbleBg(bool isDark) =>
      isDark ? const Color(0xFF1E222A) : Colors.grey.shade200;

  /// Incoming bubble main text.
  Color _bubbleText(bool isDark) => isDark ? Colors.white : Colors.black87;

  /// Headline / primary body text outside bubbles (was Colors.grey.shade800).
  Color _headlineText(bool isDark) =>
      isDark ? Colors.white : Colors.grey.shade800;

  /// Secondary text (was Colors.grey.shade700).
  Color _secondaryText(bool isDark) =>
      isDark ? Colors.white70 : Colors.grey.shade700;

  /// Tertiary / muted text (was Colors.grey.shade600).
  Color _tertiaryText(bool isDark) =>
      isDark ? Colors.white60 : Colors.grey.shade600;

  /// Dialog / popup surface background.
  Color _dialogBg(bool isDark) =>
      isDark ? const Color(0xFF1E222A) : Colors.white;

  /// Text field fill inside dialogs / input bar.
  Color _fieldFill(bool isDark) =>
      isDark ? const Color(0xFF1E222A) : const Color(0xFFF7F6FB);

  /// Generic border color for fields/cards in dialogs.
  Color _fieldBorder(bool isDark) =>
      isDark ? Colors.white12 : const Color(0xFFE2E0E9);

  String _formatVoiceTime(int seconds) {
    final safeSeconds = seconds.clamp(0, 99).toString().padLeft(2, '0');
    return '00:$safeSeconds';
  }

  Widget _voiceCircleButton({
    required Widget child,
    required VoidCallback onTap,
    required Color backgroundColor,
    Color? borderColor,
    double size = 34,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: backgroundColor,
          shape: BoxShape.circle,
          border: borderColor == null
              ? null
              : Border.all(color: borderColor, width: 1.5),
        ),
        child: Center(child: child),
      ),
    );
  }

  /// Divider color used inside the (always-white) trade card stays the same
  /// in both themes since the card itself stays white per design.

  final ValueNotifier<bool> _showScrollToLatest = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    unawaited(NotificationHandler.setChatScreenVisible(widget.isActive));
    _chatController = Get.isRegistered<ChatController>()
        ? Get.find<ChatController>()
        : Get.put(ChatController(), permanent: true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.isActive) _syncOnTabFocus();
    });
    WidgetsBinding.instance.addObserver(this);
    _checkPermissions();
    _loadMindControlPromptState();
    _scrollController.addListener(_onChatScroll);
  }

  Future<void> _checkPermissions() async {
    final permissions = await _blockService.checkPermissions();
    if (!mounted) return;
    final overlay = permissions['hasOverlayPermission'] ?? false;
    final usage = permissions['hasUsageStatsPermission'] ?? false;
    setState(() {
      _overlayGranted = overlay;
      _usageGranted = usage;
      _isCheckingPermissions = false;
    });
    if (overlay && usage) {
      unawaited(checkAndStartTradingBlockIfPermitted());
    }
  }

  Future<void> _requestOverlay() async {
    await _blockService.requestOverlayPermission();
    _checkPermissions();
  }

  Future<void> _requestUsage() async {
    await _blockService.requestUsageStatsPermission();
    _checkPermissions();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPermissions();
      unawaited(NotificationHandler.refreshPermissionStatus());
      if (widget.isActive) _syncOnTabFocus();
    }
  }

  @override
  void didUpdateWidget(ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) {
      unawaited(NotificationHandler.setChatScreenVisible(widget.isActive));
    }
    if (widget.isActive && !oldWidget.isActive) {
      if (_hideMindControlGateTemporary) {
        setState(() {
          _hideMindControlGateTemporary = false;
        });
      }
      _syncOnTabFocus();
    }
  }

  void _syncOnTabFocus() {
    if (_chatController.isClosed) return;
    // Opening the chat again makes every visible trade card fetch its market
    // price once more, so the CMP on screen is never a stale one from an
    // earlier visit.
    _livePriceFetchedKeys.clear();
    // Fallback for a dropped silent refresh push: syncFromServer upgrades to a
    // full reload when a watchlist action is still waiting on the backend.
    unawaited(
      _chatController.syncFromServer(
        silent: _chatController.messages.isNotEmpty,
      ),
    );
  }

  @override
  void dispose() {
    if (widget.isActive) {
      unawaited(NotificationHandler.setChatScreenVisible(false));
    }
    WidgetsBinding.instance.removeObserver(this);
    _jumpToLatestTimer?.cancel();
    _firstNewMessageTimer?.cancel();
    _unreadBurstTimer?.cancel();
    _disposeRecorder();
    _scrollController.removeListener(_onChatScroll);
    _textController.dispose();
    _showScrollToLatest.dispose();
    _loadingOlder.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onChatScroll() {
    _updateScrollToLatestVisibility();
    _handleScrollForOlderMessages();
  }

  void _updateScrollToLatestVisibility() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    // Reversed feed: the distance from the newest message is the offset.
    final distanceFromBottom = position.pixels;
    final shouldShow =
        position.maxScrollExtent > 120 && distanceFromBottom > 120;
    if (shouldShow != _showScrollToLatest.value) {
      _showScrollToLatest.value = shouldShow;
    }
  }

  void _jumpToLatestMessages() {
    if (!_scrollController.hasClients) return;
    _showScrollToLatest.value = false;
    _scrollToBottom(animated: true);
    _jumpToLatestTimer?.cancel();
    _jumpToLatestTimer = Timer(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      _scheduleScrollToBottom();
    });
  }

  bool _isNearBottom() {
    if (!_scrollController.hasClients) return false;
    return _scrollController.position.pixels <= 80;
  }

  String _firstMessageId(List<ChatMessage> list) {
    for (final m in list) {
      final id = m.messageId.trim();
      if (id.isNotEmpty) return id;
    }
    return '';
  }

  String _lastMessageId(List<ChatMessage> list) {
    if (list.isEmpty) return '';

    // Local AI replies can exist before the server assigns a message id.
    // Keep a session-stable fallback so replacing the waiting row with that
    // reply still triggers the new-message anchor immediately.
    final last = list.last;
    final id = last.messageId.trim();
    if (id.isNotEmpty) return id;
    final content = last is SimpleTextMessage
        ? last.text
        : (last is AiWaitingMessage ? '${last.heading}|${last.text}' : '');
    return 'local:${last.type.name}:${last.timestamp}:${content.hashCode}';
  }

  /// How close to the top the feed has to be before the next page starts
  /// loading.
  ///
  /// Waiting for the user to actually reach the top meant the request only
  /// began once the list had already hit its hard stop, so every page load
  /// read as a freeze. Roughly a screen of lead time is usually enough for the
  /// response to arrive before the user gets there, which is what makes the
  /// scroll feel continuous.
  static const double _olderMessagesPrefetchExtent = 700;

  /// Feed rows up to which the list is sized to its content instead of to the
  /// viewport, so a short conversation sits at the top of the screen.
  ///
  /// Sizing to content means every row is laid out at once, so this stays low:
  /// only a feed this short can leave empty space to begin with, and once it
  /// is longer the list fills the viewport and builds lazily again.
  static const int _topAlignFeedItemLimit = 15;

  Future<void> _handleScrollForOlderMessages() async {
    if (_loadingOlder.value) return;
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    // Reversed feed: the oldest loaded message is at maxScrollExtent, so that
    // is the end the user is heading for.
    final distanceFromOldest = position.maxScrollExtent - position.pixels;
    final atOldest = distanceFromOldest <= 24;
    // Prefetching is for someone reading back through the history, so it only
    // runs while they are scrolling that way (offset increasing). Without the
    // direction check a short conversation would fetch a page during the
    // programmatic snap to the newest message on open, flashing the spinner
    // for no reason. Reaching the end still loads regardless, for the case
    // where a fling has already settled there.
    final scrollingTowardsOlder =
        position.userScrollDirection == ScrollDirection.reverse;
    if (!atOldest &&
        !(scrollingTowardsOlder &&
            distanceFromOldest <= _olderMessagesPrefetchExtent)) {
      return;
    }
    if (!Get.isRegistered<ChatController>()) return;
    final controller = Get.find<ChatController>();
    if (controller.isLoading.value || controller.messages.isEmpty) return;
    if (!controller.hasMoreOlderMessages.value) return;
    _loadingOlder.value = true;
    _suppressAutoBottomScroll = true;
    _skipNextAutoBottomScroll = true;
    final beforeIds = controller.messages
        .map((m) => m.messageId.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    try {
      // No scroll offset to save or restore. The page lands past
      // maxScrollExtent, beyond everything the viewport is showing, so the
      // rows under the user's finger do not move by a single pixel.
      await controller.loadOlderMessages();
      if (mounted) {
        final prependedUnreadIds = <String>{};
        for (final m in controller.messages) {
          final id = m.messageId.trim();
          if (id.isEmpty) continue;
          if (beforeIds.contains(id)) break;
          if (m.isUnread) prependedUnreadIds.add(id);
        }
        if (prependedUnreadIds.isNotEmpty) {
          setState(() {
            _revealedUnreadMessageIds.addAll(prependedUnreadIds);
          });
        }
      }
    } finally {
      _loadingOlder.value = false;
      // Keep suppression for this frame so list-length rebuild won't try to
      // snap to bottom while older messages are being inserted.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _suppressAutoBottomScroll = false;
      });
    }
  }

  /// The feed is reversed, so the newest message sits at offset 0 and the
  /// bottom is a fixed target that cannot move as content grows.
  void _scrollToBottom({bool animated = false}) {
    if (!_scrollController.hasClients) return;
    final target = _scrollController.position.minScrollExtent;
    if (animated) {
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      _scrollController.jumpTo(target);
    }
  }

  void _scheduleScrollDuringTyping() {
    if (!mounted || _typingScrollPending) return;

    final now = DateTime.now();
    final elapsed = _lastTypingScrollAt == null
        ? const Duration(milliseconds: 100)
        : now.difference(_lastTypingScrollAt!);
    if (elapsed < const Duration(milliseconds: 100)) return;

    _typingScrollPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _typingScrollPending = false;
      if (!mounted || !_scrollController.hasClients) return;
      _lastTypingScrollAt = DateTime.now();
      _scrollToBottom();
    });
  }

  /// Pins the feed to the newest message after the next frame.
  ///
  /// This used to re-scroll up to eighteen times, chasing a `maxScrollExtent`
  /// that kept growing while tall rows (images, trade cards) settled. In the
  /// reversed feed the bottom is offset 0 and never moves, so one jump is
  /// exact and late layout above it changes nothing.
  void _scheduleScrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollToBottom(animated: false);
    });
  }

  /// Bring the first newly received message to the top of the viewport.
  ///
  /// The row itself performs the scroll once it builds; see
  /// [_ScrollIntoViewOnce]. If it never builds - it can be outside the
  /// list's cacheExtent - the fallback below scrolls to the bottom, which is
  /// where new messages arrive anyway.
  void _scheduleScrollToFirstNewMessage({int attempt = 0}) {
    if (_awaitingFirstNewScroll) return;

    // Called from inside build on one path, so never setState synchronously.
    _awaitingFirstNewScroll = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });

    _firstNewMessageTimer?.cancel();
    _firstNewMessageTimer = Timer(const Duration(milliseconds: 700), () {
      if (!mounted || !_awaitingFirstNewScroll) return;
      _releaseFirstNewScroll();
      // Animate first, then let the stabilisation loop correct for any late
      // layout. Jumping straight to the bottom here reads as a glitch, since
      // this path only runs after the user has already been waiting.
      _scrollToBottom(animated: true);
      _jumpToLatestTimer?.cancel();
      _jumpToLatestTimer = Timer(const Duration(milliseconds: 280), () {
        if (mounted) _scheduleScrollToBottom();
      });
    });
  }

  /// Starts the shared reveal timer for a burst of unread messages.
  ///
  /// Called from build, so it never calls setState synchronously. The ids are
  /// recomputed when the timer fires rather than captured here, so messages
  /// that arrive mid-window are revealed with the rest instead of being
  /// stranded behind an already-running timer.
  void _ensureUnreadBurstReveal(bool hasPending, ChatController controller) {
    if (!hasPending) {
      _unreadBurstTimer?.cancel();
      _unreadBurstTimer = null;
      return;
    }
    if (_unreadBurstTimer?.isActive ?? false) return;

    _unreadBurstTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      final ids = <String>[];
      for (final message in controller.displayMessages) {
        final id = message.messageId.trim();
        if (message.isUnread && !message.isFromUser && id.isNotEmpty) {
          ids.add(id);
        }
      }
      if (ids.isEmpty) return;
      setState(() => _revealedUnreadMessageIds.addAll(ids));
      _scheduleScrollAfterUnreadReveal(ids.last, controller);
    });
  }

  /// Clears the pending flag once the target row has scrolled itself in.
  void _releaseFirstNewScroll() {
    _firstNewMessageTimer?.cancel();
    if (!mounted || !_awaitingFirstNewScroll) return;
    setState(() => _awaitingFirstNewScroll = false);
  }

  void _scheduleScrollAfterUnreadReveal(
    String messageId,
    ChatController controller,
  ) {
    final isLast = messageId == _lastMessageId(controller.messages);
    if (isLast || _isNearBottom()) {
      _scheduleScrollToFirstNewMessage();
    }
  }

  /// Spreads [lx] so adjacent markers are at least [minSep] apart without
  /// reversing price order (low price → left, high → right).
  List<double> _spreadTimelineAnchorsByPrice(
    List<double> lx,
    List<double> numeric,
    double minSep,
    double maxWidth,
  ) {
    final n = lx.length;
    final order = List<int>.generate(n, (i) => i);
    order.sort((a, b) {
      final c = numeric[a].compareTo(numeric[b]);
      if (c != 0) return c;
      return a.compareTo(b);
    });
    final xs = order.map((i) => lx[i]).toList();

    for (var k = 1; k < n; k++) {
      if (xs[k] - xs[k - 1] < minSep) {
        xs[k] = xs[k - 1] + minSep;
      }
    }
    if (xs[n - 1] > maxWidth) {
      xs[n - 1] = maxWidth;
      for (var k = n - 2; k >= 0; k--) {
        if (xs[k + 1] - xs[k] < minSep) {
          xs[k] = xs[k + 1] - minSep;
        }
      }
      if (xs[0] < 0) {
        xs[0] = 0;
        for (var k = 1; k < n; k++) {
          if (xs[k] - xs[k - 1] < minSep) {
            xs[k] = xs[k - 1] + minSep;
          }
        }
      }
    }

    final out = List<double>.filled(n, 0);
    for (var k = 0; k < n; k++) {
      out[order[k]] = xs[k];
    }
    return out;
  }

  /// For trade card display: if value ends with `.00`, show whole number.
  /// Keep non-numeric and mixed values (e.g. `390 - 400`) unchanged.
  String _formatTradeCardPrice(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return raw;
    final parsed = double.tryParse(value);
    if (parsed == null) return raw;
    final fixed = parsed.toStringAsFixed(2);
    if (fixed.endsWith('.00')) {
      return parsed.toInt().toString();
    }
    return raw;
  }

  String _tradeSignalTime(String ts) {
    if (ts.isEmpty) return '';
    final parsed = DateTime.tryParse(ts);
    if (parsed == null) return ts;
    final local = parsed.toLocal();
    final h = local.hour;
    final m = local.minute.toString().padLeft(2, '0');
    final period = h >= 12 ? 'pm' : 'am';
    final hr12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return '$hr12:$m $period';
  }

  Widget _buildMarketOpenMindControlPrompt(BuildContext context, bool isDark) {
    final titleStyle = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w800,
      color: _headlineText(isDark),
    );
    final textStyle = TextStyle(
      fontSize: 15,
      color: _secondaryText(isDark),
      height: 1.4,
    );
    final timeStyle = TextStyle(fontSize: 12, color: _tertiaryText(isDark));
    final timeStr = _tradeSignalTime(DateTime.now().toUtc().toIso8601String());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Zeno Chat Bubble
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const SizedBox(width: 32),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _dialogBg(isDark),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(isDark ? 0.2 : 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Zeno',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF5A4FCF),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text('Market is Open 🔔', style: titleStyle),
                      const SizedBox(height: 8),
                      Text(
                        _mindControlPromptDeclined
                            ? 'It is advised to Active MCT to stay Disciplined with your Process as this is from app side'
                            : "It's time to activate your\nMind Control.",
                        style: textStyle,
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.bottomRight,
                        child: Text(timeStr, style: timeStyle),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
        ),

        // Action Card
        Padding(
          padding: const EdgeInsets.only(left: 32, right: 16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _dialogBg(isDark),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(isDark ? 0.2 : 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Activate Mind Control',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _headlineText(isDark),
                      ),
                    ),
                    GestureDetector(
                      onTap: () =>
                          _showMindControlInfoBottomSheet(context, isDark),
                      child: Icon(
                        Icons.info_outline,
                        size: 20,
                        color: _tertiaryText(isDark),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Obx(() {
                        final pCtrl =
                            Get.isRegistered<TradingProcessController>()
                            ? Get.find<TradingProcessController>()
                            : Get.put(TradingProcessController());
                        if (pCtrl.isUpdating.value) {
                          return Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF5A4FCF),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.center,
                            child: const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Colors.white,
                                ),
                              ),
                            ),
                          );
                        }

                        return GestureDetector(
                          onTap: () async {
                            final success = await pCtrl.activateMindControl();
                            if (success && Get.isRegistered<ChatController>()) {
                              Get.find<ChatController>().loadMessages();
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF5A4FCF),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              'Yes',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: _declineMindControlPrompt,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _fieldBorder(isDark),
                              width: 1,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'No',
                            style: TextStyle(
                              color: _headlineText(isDark),
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  DateTime? _messageDay(ChatMessage msg) {
    final ts = msg.timestamp.trim();
    if (ts.isNotEmpty) {
      final parsed = DateTime.tryParse(ts);
      if (parsed != null) {
        final local = parsed.toLocal();
        return DateTime(local.year, local.month, local.day);
      }
    }
    if (msg is DmtScoreMessage) {
      final scoreDate = msg.scoreDate.trim();
      if (scoreDate.isNotEmpty) {
        final parsed = DateTime.tryParse(scoreDate);
        if (parsed != null) {
          return DateTime(parsed.year, parsed.month, parsed.day);
        }
      }
    }
    return null;
  }

  String _chatDateLabel(DateTime day) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    if (day == today) return 'Today';
    if (day == yesterday) return 'Yesterday';
    final label = _dayMonth(day);
    return day.year == today.year ? label : '$label ${day.year}';
  }

  String _dayMonth(DateTime day) {
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final month = months[day.month - 1];
    return '${day.day} $month';
  }

  String _relativeMessageTime(String timestamp) {
    final sentAt = ChatController.parseMessageTime(timestamp);
    if (sentAt == null) return '';

    final local = sentAt.toLocal();
    final hour = local.hour == 0
        ? 12
        : (local.hour > 12 ? local.hour - 12 : local.hour);
    final period = local.hour >= 12 ? 'PM' : 'AM';
    if (local.minute == 0) return '$hour $period';

    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute $period';
  }

  String _responseAnimationKey(SimpleTextMessage msg) {
    final id = msg.messageId.trim();
    if (id.isNotEmpty) return 'id:$id';
    final timestamp = msg.timestamp.trim();
    if (timestamp.isNotEmpty) return 'time:$timestamp';
    return 'text:${msg.text.hashCode}';
  }

  bool _isResponseAnimationComplete(SimpleTextMessage msg) {
    return !msg.animateResponse ||
        _completedResponseKeys.contains(_responseAnimationKey(msg));
  }

  Widget _buildMessageWithTimestamp(
    BuildContext context,
    ChatMessage msg,
    Widget message,
  ) {
    // The thinking indicator is temporary UI, not a sent chat message.
    if (msg.type == ChatMessageType.aiWaiting) return message;
    // An expired trade prompt intentionally renders no content. Do not leave
    // its shared timestamp behind as a duplicate under the trade card.
    if (msg is TradeExecutionPromptMessage &&
        _chatController.isTradeExpired(msg.tradeData)) {
      return const SizedBox.shrink();
    }

    final isOutgoing = msg.isFromUser;
    final label = _relativeMessageTime(msg.timestamp);
    if (label.isEmpty) return message;
    if (msg.isFromUser) return message;
    if (msg is SimpleTextMessage &&
        msg.animateResponse &&
        !_isResponseAnimationComplete(msg)) {
      return message;
    }

    final isDark = _isDark(context);
    if (isOutgoing) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            message,
            Transform.translate(
              offset: const Offset(0, -8),
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  label,
                  style: TextStyle(
                    color: isDark ? Colors.white38 : const Color(0xFF8A8F98),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final isTradeCardMessage =
        msg is AgentWithButtonMessage ||
        msg is NewTradeOpportunityMessage ||
        msg is TradeExecutionPromptMessage ||
        msg is TradeExecutedMessage ||
        msg is AlertHitWithButtonMessage ||
        msg is MctPlanMessage ||
        msg is DmtScoreMessage ||
        msg is TradeSignalMessage;
    if (isTradeCardMessage) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            message,
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  label,
                  style: TextStyle(
                    color: isDark ? Colors.white38 : const Color(0xFF8A8F98),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: message),
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 2),
            child: Text(
              label,
              style: TextStyle(
                color: isDark ? Colors.white38 : const Color(0xFF8A8F98),
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const _unreadBurstWindow = Duration(seconds: 1);

  int _latestUnreadBurstStartIndex(List<ChatMessage> messages) {
    var end = -1;
    for (var i = messages.length - 1; i >= 0; i--) {
      if (messages[i].isUnread && !messages[i].isFromUser) {
        end = i;
        break;
      }
    }
    if (end < 0) return -1;

    var burstStart = end;
    while (burstStart > 0) {
      final prev = messages[burstStart - 1];
      if (!prev.isUnread) break;
      final tCurr = ChatController.parseMessageTime(
        messages[burstStart].timestamp,
      );
      final tPrev = ChatController.parseMessageTime(prev.timestamp);
      if (tCurr == null || tPrev == null) break;
      if (tCurr.difference(tPrev).abs() > _unreadBurstWindow) break;
      burstStart--;
    }

    // Keep the separator above an incoming/server message, never above an
    // outgoing user message even when both records share one unread burst.
    for (var i = burstStart; i <= end; i++) {
      if (!messages[i].isFromUser && messages[i].isUnread) return i;
    }
    return -1;
  }

  bool _isCreateProcessButtonMessage(ChatMessage msg) {
    if (msg is AgentWithButtonMessage) {
      final label = msg.buttonLabel.trim().toUpperCase();
      final text = msg.text.trim().toUpperCase();
      if (label.isEmpty ||
          label.contains('PROCESS') ||
          label.contains('CREATE') ||
          text.contains('PROCESS') ||
          text.contains('CREATE')) {
        return true;
      }
    }
    if (msg is AlertHitWithButtonMessage) {
      final label = msg.buttonLabel.trim().toUpperCase();
      final text = msg.text.trim().toUpperCase();
      if (label.contains('PROCESS') ||
          label.contains('CREATE') ||
          text.contains('PROCESS') ||
          text.contains('CREATE')) {
        return true;
      }
    }
    if (msg is TradeExecutedMessage) {
      final label = msg.buttonLabel.trim().toUpperCase();
      if (label.contains('PROCESS') || label.contains('CREATE')) {
        return true;
      }
    }
    if (msg.type == ChatMessageType.agentWithButton) {
      return true;
    }
    return false;
  }

  bool _isCreateProcessMessage(ChatMessage msg) {
    if (_isCreateProcessButtonMessage(msg)) return true;
    if (msg is SimpleTextMessage) {
      final text = msg.text.trim().toUpperCase();
      if (text.contains('CREATE A PROCESS') ||
          (text.contains('CREATE') && text.contains('PROCESS'))) {
        return true;
      }
    }
    return false;
  }

  int _findCreateProcessIndex(List<ChatMessage> messages) {
    for (var i = 0; i < messages.length; i++) {
      if (_isCreateProcessButtonMessage(messages[i])) {
        return i;
      }
    }
    for (var i = 0; i < messages.length; i++) {
      if (_isCreateProcessMessage(messages[i])) {
        return i;
      }
    }
    return -1;
  }

  List<_ChatFeedItem> _buildChatFeedItems(
    List<ChatMessage> messages, {
    required bool hasProcess,
  }) {
    if (!hasProcess) {
      return [
        for (var i = 0; i < messages.length; i++)
          _ChatFeedMessage(index: i, message: messages[i]),
      ];
    }

    final items = <_ChatFeedItem>[];
    DateTime? lastDay;
    final newMessagesAt = _latestUnreadBurstStartIndex(messages);
    final btnIdx = _findCreateProcessIndex(messages);

    bool newMessagesShown = false;
    bool firstMessageRendered = false;
    String? deferredDateLabel;
    DateTime? deferredDay;

    for (var i = 0; i < messages.length; i++) {
      final msg = messages[i];
      final day = _messageDay(msg);

      if (btnIdx >= 0 && i <= btnIdx) {
        // Collect or defer date header so it does NOT show above the Create a Process button
        if (day != null && (lastDay == null || day != lastDay)) {
          deferredDateLabel = _chatDateLabel(day);
          deferredDay = day;
        }

        // Add the message itself (which may be the button or a message preceding it)
        items.add(_ChatFeedMessage(index: i, message: msg));

        // When we just added the Create a Process button, show "New Messages" and "Today" right AFTER it
        if (i == btnIdx) {
          if (newMessagesAt >= 0 &&
              newMessagesAt <= btnIdx + 1 &&
              !newMessagesShown) {
            items.add(const _ChatFeedNewMessages());
            newMessagesShown = true;
          }

          final labelToShow =
              deferredDateLabel ??
              (lastDay == null ? _chatDateLabel(DateTime.now()) : null);
          if (labelToShow != null) {
            items.add(_ChatFeedDateHeader(label: labelToShow));
            lastDay = deferredDay ?? DateTime.now();
            deferredDateLabel = null;
            deferredDay = null;
          }
        }
      } else {
        // When create a process button is gone (deleted by backend), show Today tag at the start of the first message
        if (btnIdx == -1 && !firstMessageRendered) {
          final firstDay = day ?? DateTime.now();
          items.add(_ChatFeedDateHeader(label: _chatDateLabel(firstDay)));
          lastDay = firstDay;
          firstMessageRendered = true;
        }

        // Normal processing for messages after the Create a Process button (or when no button exists)
        if (i == newMessagesAt && !newMessagesShown) {
          items.add(const _ChatFeedNewMessages());
          newMessagesShown = true;
        }

        if (day != null && (lastDay == null || day != lastDay)) {
          items.add(_ChatFeedDateHeader(label: _chatDateLabel(day)));
          lastDay = day;
        }

        items.add(_ChatFeedMessage(index: i, message: msg));
        firstMessageRendered = true;
      }
    }
    return items;
  }

  Widget _buildDateSeparator(String label, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Divider(
              color: isDark ? const Color(0xFF2E3440) : Colors.grey.shade300,
              thickness: 1,
              height: 1,
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF242A36) : Colors.grey.shade200,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : Colors.grey.shade700,
              ),
            ),
          ),
          Expanded(
            child: Divider(
              color: isDark ? const Color(0xFF2E3440) : Colors.grey.shade300,
              thickness: 1,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNewMessagesSeparator(BuildContext context) {
    final isDark = _isDark(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 1,
              child: CustomPaint(
                painter: _DottedLinePainter(
                  color: isDark
                      ? const Color(0xFF8F7BDD)
                      : const Color(0xFFB9A5FF),
                  strokeWidth: 1.5,
                  dashWidth: 5,
                  gap: 4,
                ),
              ),
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF2B2440) : const Color(0xFFE7DEFF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'New Messages',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : AppColors.primary,
              ),
            ),
          ),
          Expanded(
            child: SizedBox(
              height: 1,
              child: CustomPaint(
                painter: _DottedLinePainter(
                  color: isDark
                      ? const Color(0xFF8F7BDD)
                      : const Color(0xFFB9A5FF),
                  strokeWidth: 1.5,
                  dashWidth: 5,
                  gap: 4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark(context);
    final allGranted = _overlayGranted && _usageGranted;

    return GetBuilder<ChatController>(
      init: _chatController,
      autoRemove: false,
      builder: (controller) {
        final processController = Get.put(TradingProcessController());

        return Obx(() {
          final process = processController.currentProcess.value;
          final isProcessLoading = processController.isLoading.value;

          if (isProcessLoading && process == null) {
            return Scaffold(
              backgroundColor: _screenBg(isDark),
              body: const Center(child: CircularProgressIndicator()),
            );
          }

          // If no process exists, bypass gates and show chat (which contains the "create process" flow)
          if (process == null) {
            return _buildMainChat(context, isDark, controller);
          }

          // If process exists, enforce permissions
          if (_isCheckingPermissions) {
            return Scaffold(
              backgroundColor: _screenBg(isDark),
              body: const Center(child: CircularProgressIndicator()),
            );
          }

          if (!allGranted) {
            return _buildPermissionGateUI(isDark);
          }

          // Everything is active or market is closed, show the chat
          return _buildMainChat(context, isDark, controller);
        });
      },
    );
  }

  Widget _buildMainChat(
    BuildContext context,
    bool isDark,
    ChatController controller,
  ) {
    return Scaffold(
      backgroundColor: _screenBg(isDark),
      body: SafeArea(
        child: Column(
          children: [
            // _buildHeader(context, controller),
            ValueListenableBuilder<bool>(
              valueListenable:
                  NotificationHandler.notificationPermissionRequired,
              builder: (context, permissionRequired, _) {
                if (!permissionRequired) return const SizedBox.shrink();
                return _buildNotificationPermissionBadge(context, isDark);
              },
            ),
            Expanded(
              child: Obx(() {
                if (controller.isLoading.value) {
                  return const Center(child: CircularProgressIndicator());
                }

                final processController = Get.put(TradingProcessController());
                final process = processController.currentProcess.value;
                if (process != null &&
                    process.isMindControllActive == 0 &&
                    _isMarketOpen) {
                  return ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    children: [
                      _buildMarketOpenMindControlPrompt(context, isDark),
                    ],
                  );
                }

                final displayMessages = controller.displayMessages;
                final currentFirstId = _firstMessageId(displayMessages);
                final currentLastId = _lastMessageId(displayMessages);
                final wasNearBottom = _isNearBottom();
                final messageCountChanged =
                    _lastMessageCount != displayMessages.length;
                final lastMessageChanged =
                    _previousLastMessageId.isNotEmpty &&
                    currentLastId.isNotEmpty &&
                    _previousLastMessageId != currentLastId;
                if (messageCountChanged || lastMessageChanged) {
                  _lastMessageCount = displayMessages.length;
                  if (!_didInitialBottomSnap && displayMessages.isNotEmpty) {
                    _didInitialBottomSnap = true;
                    _scheduleScrollToBottom();
                  } else if (_skipNextAutoBottomScroll) {
                    _skipNextAutoBottomScroll = false;
                  } else if (_previousFirstMessageId.isNotEmpty &&
                      currentFirstId.isNotEmpty &&
                      _previousFirstMessageId != currentFirstId &&
                      _previousLastMessageId == currentLastId) {
                    // Older history prepended at top -> keep user's viewport.
                  } else if (!_suppressAutoBottomScroll &&
                      _previousLastMessageId.isNotEmpty &&
                      currentLastId.isNotEmpty &&
                      _previousLastMessageId != currentLastId) {
                    // New messages appended at bottom -> show the start of the
                    // new-message block, leaving the latest-message arrow intact.
                    _scheduleScrollToFirstNewMessage();
                  } else if (!_suppressAutoBottomScroll &&
                      wasNearBottom &&
                      _previousLastMessageId.isEmpty &&
                      currentLastId.isNotEmpty) {
                    // Fallback: if IDs were absent previously but user was already at end.
                    _scheduleScrollToFirstNewMessage();
                  }
                }
                _previousFirstMessageId = currentFirstId;
                _previousLastMessageId = currentLastId;

                // If user tapped a "DMT score" notification, auto-open the
                // unread DMT score popup for the matching (or latest) message.
                if (NotificationHandler.dmtScoreAutoOpenPending) {
                  final pendingDate =
                      NotificationHandler.dmtScoreAutoOpenScoreDate;
                  DmtScoreMessage? target;
                  for (var i = controller.messages.length - 1; i >= 0; i--) {
                    final msg = controller.messages[i];
                    if (msg is! DmtScoreMessage) continue;
                    final id = msg.messageId.trim();
                    if (id.isEmpty) continue;
                    if (!msg.isUnread) continue;
                    if (_dmtScorePopupAnimatedIds.contains(id)) continue;
                    if (pendingDate != null && pendingDate.isNotEmpty) {
                      if (msg.scoreDate.trim() != pendingDate.trim()) continue;
                    }
                    target = msg;
                    break;
                  }

                  if (target != null) {
                    final t = target;
                    NotificationHandler.clearDmtScoreAutoOpen();
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted) return;
                      final id = t.messageId.trim();
                      setState(() => _dmtScorePopupAnimatedIds.add(id));
                      showDmtScorePopup(
                        context,
                        scoreDate: t.scoreDate,
                        instructionsScore: t.instructionsScore,
                        commitmentScore: t.commitmentScore,
                        acceptanceScore: t.acceptanceScore,
                        patienceScore: t.patienceScore,
                        consistencyScore: t.consistencyScore,
                        dmtTotalScore: t.dmtTotalScore,
                        dmtMaxScore: t.dmtMaxScore,
                        hasAcceptanceScore: t.hasAcceptanceScore,
                        acceptanceIsNa: t.acceptanceIsNa,
                        acceptanceNote: t.acceptanceNote,
                        animateReveal: true,
                      );
                    });
                  }
                }
                final reversedFeedItems = _buildChatFeedItems(
                  displayMessages,
                  hasProcess: process != null,
                ).reversed.toList();
                final firstNewMessageIndex = _latestUnreadBurstStartIndex(
                  displayMessages,
                );

                // Only the first still-hidden unread row draws the indicator;
                // the rest render nothing until the burst reveals together.
                var firstPendingUnreadId = '';
                for (final message in displayMessages) {
                  final id = message.messageId.trim();
                  if (message.isUnread &&
                      !message.isFromUser &&
                      id.isNotEmpty &&
                      !_revealedUnreadMessageIds.contains(id)) {
                    firstPendingUnreadId = id;
                    break;
                  }
                }
                _ensureUnreadBurstReveal(
                  firstPendingUnreadId.isNotEmpty,
                  controller,
                );

                // A reversed list anchors its content to the bottom, so two or
                // three messages used to sit at the very end of the screen with
                // a tall empty band above them. Below the row limit the list is
                // sized to its content and aligned to the top, which closes the
                // band; past it the list fills the viewport exactly as before.
                final sizeFeedToContent =
                    reversedFeedItems.length <= _topAlignFeedItemLimit;
                return Stack(
                  children: [
                    displayMessages.isEmpty
                        ? ListView(
                            controller: _scrollController,
                            children: [
                              SizedBox(
                                height: 420,
                                child: Center(
                                  child: Text(
                                    'No messages yet.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: _secondaryText(isDark),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Align(
                            // Only bites while the list is sized to its
                            // content: a viewport-sized list fills this and
                            // the alignment makes no difference.
                            alignment: Alignment.topCenter,
                            child: ListView.builder(
                              controller: _scrollController,
                              shrinkWrap: sizeFeedToContent,
                              // Newest at offset 0, growing upwards into the
                              // history. A forward list can only *estimate* the
                              // height of rows prepended above the viewport, so
                              // every page of older messages shifted the content
                              // under the user's finger and no offset correction
                              // could be exact. Reversed, a page of history is
                              // appended past the far end of the scroll range
                              // instead, which cannot move what is on screen —
                              // the list stays put with no correction at all.
                              reverse: true,
                              cacheExtent: 500,
                              addRepaintBoundaries: true,
                              addAutomaticKeepAlives: true,
                              physics: const AlwaysScrollableScrollPhysics(
                                parent: BouncingScrollPhysics(),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              itemCount: reversedFeedItems.length,
                              itemBuilder: (_, i) {
                                // Reversed twice — the list paints index 0 at the
                                // bottom — so rows, date headers and the unread
                                // separator keep the exact order they had.
                                final item = reversedFeedItems[i];
                                Widget childWidget;
                                var isFirstNewMessage = false;
                                if (item is _ChatFeedDateHeader) {
                                  childWidget = KeyedSubtree(
                                    key: ValueKey('chat_date_${item.label}'),
                                    child: _buildDateSeparator(
                                      item.label,
                                      isDark,
                                    ),
                                  );
                                } else if (item is _ChatFeedNewMessages) {
                                  childWidget = KeyedSubtree(
                                    key: const ValueKey('chat_new_messages'),
                                    child: _buildNewMessagesSeparator(context),
                                  );
                                } else {
                                  final msgItem = item as _ChatFeedMessage;
                                  isFirstNewMessage =
                                      msgItem.index == firstNewMessageIndex;
                                  final msg = msgItem.message;
                                  final bubble = _buildMessage(
                                    context,
                                    msg,
                                    controller,
                                  );
                                  final bubbleWithTimestamp =
                                      _buildMessageWithTimestamp(
                                        context,
                                        msg,
                                        bubble,
                                      );
                                  final rowKey = msg.messageId.trim().isNotEmpty
                                      ? ValueKey(
                                          'chat_row_${msg.messageId}_${msg.type.name}',
                                        )
                                      : ValueKey(
                                          'chat_row_fallback_${msg.type.name}_${msgItem.index}',
                                        );
                                  final id = msg.messageId.trim();
                                  if (!msg.isUnread ||
                                      msg.isFromUser ||
                                      id.isEmpty) {
                                    childWidget = KeyedSubtree(
                                      key: rowKey,
                                      child: bubbleWithTimestamp,
                                    );
                                  } else if (_revealedUnreadMessageIds.contains(
                                    id,
                                  )) {
                                    childWidget = KeyedSubtree(
                                      key: rowKey,
                                      child: bubbleWithTimestamp,
                                    );
                                  } else {
                                    childWidget = KeyedSubtree(
                                      key: rowKey,
                                      child: id == firstPendingUnreadId
                                          ? const _UnreadRevealIndicator()
                                          : const SizedBox.shrink(),
                                    );
                                  }
                                }
                                if (isFirstNewMessage) {
                                  childWidget = _ScrollIntoViewOnce(
                                    enabled: _awaitingFirstNewScroll,
                                    onDone: _releaseFirstNewScroll,
                                    child: childWidget,
                                  );
                                }
                                return RepaintBoundary(child: childWidget);
                              },
                            ),
                          ),
                    // Floated over the feed rather than inserted into it: a
                    // row at index 0 would shift every message down the moment
                    // loading starts and back up when the page lands, which is
                    // the jump this is meant to replace.
                    ValueListenableBuilder<bool>(
                      valueListenable: _loadingOlder,
                      builder: (context, loading, child) {
                        if (!loading) return const SizedBox.shrink();
                        return Positioned(
                          top: 10,
                          left: 0,
                          right: 0,
                          child: Center(child: child),
                        );
                      },
                      child: Material(
                        elevation: 3,
                        color: isDark ? const Color(0xFF1E222A) : Colors.white,
                        shadowColor: Colors.black26,
                        borderRadius: BorderRadius.circular(20),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    AppColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 9),
                              Text(
                                'Loading earlier messages',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _secondaryText(isDark),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: _showScrollToLatest,
                      builder: (context, show, child) {
                        if (!show) return const SizedBox.shrink();
                        return Positioned(
                          right: 16,
                          bottom: 12,
                          child: Material(
                            elevation: 4,
                            color: isDark
                                ? const Color(0xFF1E222A)
                                : Colors.white,
                            shape: const CircleBorder(),
                            shadowColor: Colors.black26,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _jumpToLatestMessages,
                              child: const Padding(
                                padding: EdgeInsets.all(10),
                                child: Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: AppColors.primary,
                                  size: 28,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                );
              }),
            ),
            Obx(() {
              final processController = Get.put(TradingProcessController());
              final process = processController.currentProcess.value;
              final isPromptShowing =
                  process != null &&
                  process.isMindControllActive == 0 &&
                  _isMarketOpen;
              if (isPromptShowing) return const SizedBox.shrink();
              return _buildInput(context, controller, _textController);
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationPermissionBadge(BuildContext context, bool isDark) {
    // Full-bleed strip: no side or top border, just a hairline separating it
    // from the feed. A boxed card here reads as an error state rather than a
    // dismissible nudge.
    final backgroundColor = isDark
        ? const Color(0xFF2A2416)
        : const Color(0xFFFFFBEB);
    final accent = isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
    final titleColor = isDark ? Colors.white : const Color(0xFF78350F);
    final bodyColor = isDark ? Colors.white70 : const Color(0xFF92400E);

    return ValueListenableBuilder<bool>(
      valueListenable: NotificationHandler.notificationPermissionRequesting,
      builder: (context, requesting, _) {
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 11, 12, 11),
          decoration: BoxDecoration(
            color: backgroundColor,
            border: Border(
              bottom: BorderSide(
                color: accent.withValues(alpha: isDark ? 0.28 : 0.22),
              ),
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.notifications_off_rounded, size: 19, color: accent),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Notifications are off',
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'You may miss trade alerts and updates.',
                      style: TextStyle(
                        color: bodyColor,
                        fontSize: 11.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              PressableScale(
                enabled: !requesting,
                child: Material(
                  color: requesting ? accent.withValues(alpha: 0.4) : accent,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: requesting
                        ? null
                        : () => NotificationHandler.requestPermissions(
                            openSettingsIfStillDenied: true,
                          ),
                    child: Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      child: requesting
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Colors.white,
                                ),
                              ),
                            )
                          : const Text(
                              'Enable',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showMindControlInfoBottomSheet(BuildContext context, bool isDark) {
    showAppModalSheet<void>(
      context: context,
      backgroundColor: _dialogBg(isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 24),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                'What is Mind Control?',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: _headlineText(isDark),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Mind Control helps you stay focused on your trading process and protects you from impulsive decisions like FOMO, Fear and Revenge Trading.',
                style: TextStyle(
                  fontSize: 16,
                  height: 1.5,
                  color: _secondaryText(isDark),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'When activated, Zeno stays with you during the market and helps you follow your defined process.',
                style: TextStyle(
                  fontSize: 16,
                  height: 1.5,
                  color: _secondaryText(isDark),
                ),
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    elevation: 0,
                  ),
                  child: const Text(
                    'Got it',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMindControlGateUI(
    bool isDark,
    TradingProcessController processController,
  ) {
    return Scaffold(
      backgroundColor: _screenBg(isDark),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(),
              Icon(
                Icons.psychology_outlined,
                size: 80,
                color: AppColors.primary,
              ),
              const SizedBox(height: 24),
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Activate Mind Control\nGuard '),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: GestureDetector(
                        onTap: () =>
                            _showMindControlInfoBottomSheet(context, isDark),
                        child: Icon(
                          Icons.info_outline_rounded,
                          color: _headlineText(isDark),
                          size: 26,
                        ),
                      ),
                    ),
                  ],
                ),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: _headlineText(isDark),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'You have created a trading process. To protect your capital and maintain discipline, you must activate Mind Control Guard.',
                style: TextStyle(
                  fontSize: 16,
                  color: _secondaryText(isDark),
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 40),
              Obx(
                () => SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: processController.isUpdating.value
                        ? null
                        : () async {
                            final success = await processController
                                .activateMindControl();
                            if (success && Get.isRegistered<ChatController>()) {
                              Get.find<ChatController>().loadMessages();
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      elevation: 2,
                    ),
                    child: processController.isUpdating.value
                        ? const SizedBox(
                            height: 24,
                            width: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            'Activate Now',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () {
                  setState(() => _hideMindControlGateTemporary = true);
                },
                child: Text(
                  'I will do it later',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: _secondaryText(isDark),
                  ),
                ),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionGateUI(bool isDark) {
    return Scaffold(
      backgroundColor: _screenBg(isDark),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(),
              Icon(Icons.security_rounded, size: 80, color: AppColors.primary),
              const SizedBox(height: 24),
              Text(
                'Permissions Required',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: _headlineText(isDark),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'To create a seamless process and use app block services, please allow the following permissions.',
                style: TextStyle(
                  fontSize: 16,
                  color: _secondaryText(isDark),
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 40),
              _buildPermissionCard(
                title: 'Display Over Apps',
                description: 'Required to show overlay alerts.',
                icon: Icons.layers_outlined,
                isGranted: _overlayGranted,
                onTap: _requestOverlay,
                isDark: isDark,
              ),
              const SizedBox(height: 16),
              _buildPermissionCard(
                title: 'Usage Access',
                description: 'Required for app blocking services.',
                icon: Icons.analytics_outlined,
                isGranted: _usageGranted,
                onTap: _requestUsage,
                isDark: isDark,
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionCard({
    required String title,
    required String description,
    required IconData icon,
    required bool isGranted,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E222A) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isGranted
              ? Colors.green.withOpacity(0.5)
              : (isDark ? Colors.white12 : Colors.grey.shade300),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: isGranted
                ? Colors.green.withOpacity(0.1)
                : AppColors.primary.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            isGranted ? Icons.check_circle_rounded : icon,
            color: isGranted ? Colors.green : AppColors.primary,
            size: 28,
          ),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 16,
            color: _headlineText(isDark),
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4.0),
          child: Text(
            description,
            style: TextStyle(fontSize: 13, color: _secondaryText(isDark)),
          ),
        ),
        trailing: isGranted
            ? const SizedBox.shrink()
            : ElevatedButton(
                onPressed: onTap,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Allow',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, ChatController controller) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          GestureDetector(
            onTap: widget.onMonkkTap,
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.asset(
                    "assets/logo.jpg",
                    height: 26,
                    width: 26,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Zeno AI',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessage(
    BuildContext context,
    ChatMessage msg,
    ChatController controller,
  ) {
    switch (msg.type) {
      case ChatMessageType.simpleText:
        return _buildSimpleText(context, msg as SimpleTextMessage);
      case ChatMessageType.voiceMessage:
        return _buildVoiceMessage(context, msg as VoiceMessage);
      case ChatMessageType.aiWaiting:
        return _buildAiWaiting(context, msg as AiWaitingMessage);
      case ChatMessageType.agentWithButton:
        return _buildAgentWithButton(context, msg as AgentWithButtonMessage);
      case ChatMessageType.newTradeOpportunity:
        return _buildNewTradeOpportunity(
          context,
          msg as NewTradeOpportunityMessage,
          controller,
        );
      case ChatMessageType.tradeExecutionPrompt:
        return _buildTradeExecutionPrompt(
          context,
          msg as TradeExecutionPromptMessage,
          controller,
        );
      case ChatMessageType.tradeExecuted:
        return _buildTradeExecuted(
          context,
          msg as TradeExecutedMessage,
          controller,
        );
      case ChatMessageType.alertHitWithButton:
        return _buildAlertHitWithButton(
          context,
          msg as AlertHitWithButtonMessage,
          controller,
        );
      case ChatMessageType.mctPlan:
        return _buildMctPlan(context, msg as MctPlanMessage);
      case ChatMessageType.dmtScore:
        return _buildDmtScore(context, msg as DmtScoreMessage);
      case ChatMessageType.tradeSignal:
        return _buildTradeSignal(
          context,
          msg as TradeSignalMessage,
          controller,
        );
    }
  }

  /// Whole watchlist-flow trade message: the usual trade card plus the
  /// watchlist prompt, in a single bubble under a single timestamp.
  ///
  /// Step 1 - guard banner, instruction and an active ADD TO WATCHLIST button.
  /// Step 2 - after that button is used it greys out and the
  ///          "Have you added this Trade to your Watchlist ?" YES / NO row
  ///          appears underneath.
  /// YES applies the GTT with no confirmation popup; NO returns to step 1.
  ///
  /// Reached only when [NewTradeOpportunityMessage.isWatchlistFlow] is set,
  /// so trades without the flag keep the normal flow untouched.
  Widget _buildAddToWatchlist(
    BuildContext context,
    NewTradeOpportunityMessage msg,
    ChatController controller,
  ) {
    final isDark = _isDark(context);
    final key = _watchlistKey(msg);
    // action_taken from the backend, or a YES tapped in this session.
    final isAdded = _isActionTaken(msg);
    final isDone = !_showButtons(msg);
    final askingConfirmation = !isDone && _expandedWatchlistKeys.contains(key);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Unchanged trade card.
          _buildTradeOpportunityCard(
            context,
            msg,
            showInvalidOverlay: controller.isTradeExpired(msg),
            hideMarketPrice: false,
          ),
          const SizedBox(height: 16),
          _watchlistGuardBanner(isDark),
          const SizedBox(height: 12),
          // The copy swaps after NO, so cross-fade and resize rather than
          // letting the paragraph jump.
          AppSwitcher(
            alignment: Alignment.topLeft,
            child: Text(
              _declinedWatchlistKeys.contains(key)
                  ? _watchlistDeclinedPrompt
                  : _watchlistPrompt,
              key: ValueKey(_declinedWatchlistKeys.contains(key)),
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: _headlineText(isDark),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Active until it has been used, then greyed out while the
          // confirmation question is on screen, and permanently once the
          // trade has been added.
          //
          // The label tracks action_taken only. An expired-but-unanswered
          // trade is also disabled, and must not claim it was added.
          _tradePromptPrimaryButton(
            label: isAdded ? _watchlistAddedLabel : msg.watchlistButtonLabel,
            icon: isAdded
                ? Icons.check_circle_outline_rounded
                : Icons.open_in_new_rounded,
            isCompleted: isAdded,
            enabled: !isDone && !askingConfirmation,
            busyKey: 'watchlist-open-$key',
            onTap: () => _openWatchlistApp(msg, controller),
          ),

          // Expands and collapses instead of appearing in one frame.
          AppSwitcher(
            child: !askingConfirmation
                ? const SizedBox(width: double.infinity)
                : Column(
                    key: const ValueKey('watchlist-confirm'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 18),
                      Text(
                        'Have you added this Trade to your Watchlist ?',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          height: 1.4,
                          color: _headlineText(isDark),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _watchlistChoiceButton(
                              label: 'YES',
                              busyKey: 'watchlist-yes-$key',
                              onTap: () =>
                                  _confirmWatchlistAdded(msg, controller),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _watchlistChoiceButton(
                              label: 'NO',
                              onTap: () => _declineWatchlistAdd(msg),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// Unlocked-padlock banner above the watchlist instruction.
  /// "Trade Signal" label that sits directly above a trade card.
  Widget _tradeSignalHeader(bool isDark) {
    final accent = isDark ? AppColors.primaryViolet : AppColors.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.trending_up_rounded, size: 20, color: accent),
        const SizedBox(width: 7),
        Text(
          'Trade Signal',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: accent,
            letterSpacing: 0.1,
          ),
        ),
      ],
    );
  }

  /// The alert text as a card with a trend mark.
  ///
  /// [accent] colours the mark and the panel for the hit being reported: the
  /// default lavender for an entry hit, red for a stop loss, green for a
  /// target. Entry, SL and target hits therefore read as one family.
  ///
  /// Formatting is left entirely to the backend: [_buildRichMessageContent]
  /// already renders <b>, <strong>, **bold**, <i>, <u> and <br>, so whatever
  /// the server marks up is what gets emphasised. No word is bolded here by
  /// pattern-matching the copy.
  Widget _hitAlertCard(
    String rawText,
    bool isDark, {
    IconData icon = Icons.trending_up_rounded,
    Color? accent,
  }) {
    final mark = accent ?? AppColors.primaryBlue;
    // Flat panel, no border or shadow. The entry hit keeps the exact lavender
    // it shipped with; a tinted hit derives a paler wash from its own accent
    // so the badge still reads as a distinct disc on top of it.
    final panel = accent == null
        ? (isDark
              ? AppColors.primary.withValues(alpha: 0.16)
              : const Color(0xFFF4F2FE))
        : accent.withValues(alpha: isDark ? 0.12 : 0.07);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 18, 14),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        // Centre the mark against the whole text block; `start` left it
        // pinned to the first line and reading as misaligned.
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Tinted disc behind the trend arrow, as on every hit card.
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: mark.withValues(alpha: isDark ? 0.26 : 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 24, color: mark),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: _buildRichMessageContent(
              rawText.trim(),
              isDark,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  /// The sentence on a watchlist hit card, broken over three lines exactly as
  /// the design has it:
  ///
  ///     Stop Loss for
  ///     SENSEX 73500 22 Oct CE
  ///     is **HIT** at 18 Dec 14:20.
  ///
  /// The contract sits on its own line so the instrument, strike, expiry and
  /// option type stay together instead of wrapping wherever the width runs
  /// out, and only "HIT." is emphasised.
  ///
  /// Composed here rather than taken from the server copy so the entry, stop
  /// loss and target cards all name the contract in the same words. Falls back
  /// to whatever the backend sent when the payload carries no symbol, or for a
  /// hit that is none of the three.
  String _hitCardText(AlertHitWithButtonMessage msg) {
    final symbol = _formattedSymbolFor(msg);
    final String subject;
    if (msg.isSlHit) {
      subject = 'Stop Loss';
    } else if (msg.isTargetHit) {
      subject = 'Target';
    } else if (msg.isGttHit) {
      subject = 'Entry Level';
    } else {
      return msg.text;
    }

    final text = symbol.isEmpty
        ? msg.text
        : '$subject for<br>$symbol<br>is <b>HIT</b>.';
    final time = msg.hitTime?.toLocal();
    if (time == null || text.trim().isEmpty) return text;

    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    final prefix = text.trimRight().replaceFirst(RegExp(r'\.$'), '');
    return '$prefix at ${_dayMonth(time)} $hour:$minute.';
  }

  /// Mark and tint for a hit card: red falling trend for a stop loss, green
  /// rising trend for a target, the default lavender rise for an entry hit.
  ({IconData icon, Color? accent}) _hitCardMark(AlertHitWithButtonMessage msg) {
    if (msg.isSlHit) {
      return (
        icon: Icons.trending_down_rounded,
        accent: const Color(0xFFCC3B4D),
      );
    }
    if (msg.isTargetHit) {
      return (
        icon: Icons.trending_up_rounded,
        accent: const Color(0xFF208052),
      );
    }
    return (icon: Icons.trending_up_rounded, accent: null);
  }

  /// Padlock line used by every watchlist / BM bubble, so the guard state is
  /// stated the same way at each step of the flow. No background: it sits
  /// directly on the bubble.
  ///
  /// [isActive] closes the padlock, for a step where the guard is back on.
  Widget _watchlistGuardBanner(bool isDark, {bool isActive = false}) {
    final foreground = isDark ? Colors.white : const Color(0xFF1E1B4B);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(
          isActive ? Icons.lock_rounded : Icons.lock_open_rounded,
          size: 19,
          color: AppColors.primaryBlue,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            isActive
                ? 'Mind Control Guard is Activated.'
                : 'Mind Control Guard is De-Activated.',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
        ),
      ],
    );
  }

  /// Copies the symbol, opens the broker app, then asks for confirmation.
  ///
  /// The only place the symbol is put on the clipboard: this is the step where
  /// the user has to search for the instrument to add it to their watchlist.
  Future<void> _openWatchlistApp(
    NewTradeOpportunityMessage msg,
    ChatController controller,
  ) async {
    setState(() => _expandedWatchlistKeys.add(_watchlistKey(msg)));
    _markTradingAppOpened(msg);
    await _openTradingApp(msg, controller, copySymbol: true);
  }

  /// Runs a button's action with immediate visual feedback.
  ///
  /// The button disables and shows a spinner for the whole round trip, and
  /// repeat taps while it is in flight are dropped. Without this the button
  /// looks untouched until the API answers.
  Future<void> _runButtonAction(
    String key,
    FutureOr<void> Function() action,
  ) async {
    if (key.isEmpty) {
      await action();
      return;
    }
    if (_busyButtonKeys.contains(key)) return;
    setState(() => _busyButtonKeys.add(key));
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busyButtonKeys.remove(key));
    }
  }

  /// Stable identity for a watchlist row, so the panel stays open across the
  /// controller's periodic message refreshes.
  String _watchlistKey(NewTradeOpportunityMessage msg) {
    final messageId = msg.messageId.trim();
    if (messageId.isNotEmpty) return 'message:$messageId';
    final tradeId = msg.tradeId.trim();
    return tradeId.isNotEmpty ? 'trade:$tradeId' : 'watchlist';
  }

  /// YES: applies the GTT straight away, with no confirmation popup.
  Future<void> _confirmWatchlistAdded(
    NewTradeOpportunityMessage msg,
    ChatController controller,
  ) async {
    final applied = await controller.applyWatchlistGtt(msg);
    if (!mounted) return;
    if (!applied) return;

    final messageId = msg.messageId.trim();
    final tradeId = msg.tradeId.trim();
    setState(() {
      _expandedWatchlistKeys.remove(_watchlistKey(msg));
      if (messageId.isNotEmpty) _actionTakenMessageIds.add(messageId);
      if (tradeId.isNotEmpty) _actionTakenTradeIds.add(tradeId);
    });
  }

  /// NO: re-enables the button and swaps the instruction above it.
  ///
  /// Purely local — nothing is sent to the backend.
  void _declineWatchlistAdd(NewTradeOpportunityMessage msg) {
    final key = _watchlistKey(msg);
    setState(() {
      _expandedWatchlistKeys.remove(key);
      _declinedWatchlistKeys.add(key);
    });
  }

  Widget _watchlistChoiceButton({
    required String label,
    required FutureOr<void> Function() onTap,
    String busyKey = '',
  }) {
    final isDark = _isDark(context);
    const primaryColor = Color(0xFF2B4BF2);
    final isBusy = busyKey.isNotEmpty && _busyButtonKeys.contains(busyKey);
    return PressableScale(
      enabled: !isBusy,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: isBusy
              ? null
              : () {
                  if (_enforceMindControlOnClick()) return;
                  _runButtonAction(busyKey, onTap);
                },
          child: Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E222A) : Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: primaryColor, width: 1.8),
            ),
            child: isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
                    ),
                  )
                : Text(
                    label,
                    style: const TextStyle(
                      color: primaryColor,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      letterSpacing: 0.6,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildAiWaiting(BuildContext context, AiWaitingMessage msg) {
    return AiWaitingStatusBubble(
      key: ValueKey('ai_waiting_${msg.messageId}_${msg.text}'),
      text: msg.text,
      subtitle: msg.subtitle,
      showAvatar: false,
    );
  }

  Widget _buildDmtScore(BuildContext context, DmtScoreMessage msg) {
    final isDark = _isDark(context);
    final mctAnalysisText = _dmtMctAnalysisText(msg);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildRichMessageContent(
            msg.headline.isNotEmpty
                ? msg.headline
                : 'Your daily discipline analysis is ready.',
            isDark,
          ),
          if (mctAnalysisText.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildRichMessageContent(mctAnalysisText, isDark),
          ],
          const SizedBox(height: 12),
          _tradePromptPrimaryButton(
            label: 'View Discipline Analysis',
            icon: Icons.analytics_outlined,
            onTap: () {
              final id = msg.messageId.trim();
              final shouldAnimate =
                  msg.isUnread &&
                  id.isNotEmpty &&
                  !_dmtScorePopupAnimatedIds.contains(id);
              showDmtScorePopup(
                context,
                scoreDate: msg.scoreDate,
                instructionsScore: msg.instructionsScore,
                commitmentScore: msg.commitmentScore,
                acceptanceScore: msg.acceptanceScore,
                patienceScore: msg.patienceScore,
                consistencyScore: msg.consistencyScore,
                dmtTotalScore: msg.dmtTotalScore,
                dmtMaxScore: msg.dmtMaxScore,
                hasAcceptanceScore: msg.hasAcceptanceScore,
                acceptanceIsNa: msg.acceptanceIsNa,
                acceptanceNote: msg.acceptanceNote,
                animateReveal: shouldAnimate,
              ).then((_) {
                if (!mounted || !shouldAnimate || id.isEmpty) return;
                setState(() => _dmtScorePopupAnimatedIds.add(id));
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMctPlan(BuildContext context, MctPlanMessage _) {
    final isDark = _isDark(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildRichMessageContent(
            'Your MCT plan for today is available.',
            isDark,
          ),
          const SizedBox(height: 12),
          _tradePromptPrimaryButton(
            label: 'MCT PLAN FOR TODAY',
            icon: Icons.event_note_outlined,
            onTap: () {
              final mctController =
                  Get.isRegistered<MctPlanNotificationController>()
                  ? Get.find<MctPlanNotificationController>()
                  : Get.put(MctPlanNotificationController(), permanent: true);
              mctController.requestOpen();
            },
          ),
        ],
      ),
    );
  }

  String _dmtMctAnalysisText(DmtScoreMessage msg) {
    final paragraphs = <String>[];
    if (msg.mctAnalysisTitle.isNotEmpty) {
      paragraphs.add('**${msg.mctAnalysisTitle}**');
    }
    if (msg.mctAnalysisBody.isNotEmpty) paragraphs.add(msg.mctAnalysisBody);
    for (final section in msg.mctAnalysisSections) {
      final heading = section.heading.trim();
      final content = section.content.trim();
      if (heading.isNotEmpty && content.isNotEmpty) {
        paragraphs.add('**$heading**\n$content');
      } else if (heading.isNotEmpty) {
        paragraphs.add('**$heading**');
      } else if (content.isNotEmpty) {
        paragraphs.add(content);
      }
    }
    return paragraphs.join('\n\n');
  }

  static String _formatIndianCurrency(String raw) {
    if (raw.trim().isEmpty) return '0.00';
    final clean = raw.trim().replaceAll(',', '');
    final numVal = double.tryParse(clean);
    if (numVal == null) return raw;
    final parts = clean.split('.');
    final intPart = parts[0];
    final decPart = parts.length > 1 ? '.${parts[1]}' : '';

    final digits = intPart.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length <= 3) {
      return (intPart.startsWith('-') ? '-' : '') + digits + decPart;
    }

    final lastThree = digits.substring(digits.length - 3);
    var other = digits.substring(0, digits.length - 3);
    final groups = <String>[];
    while (other.length > 2) {
      groups.insert(0, other.substring(other.length - 2));
      other = other.substring(0, other.length - 2);
    }
    if (other.isNotEmpty) {
      groups.insert(0, other);
    }
    groups.add(lastThree);
    final formatted = groups.join(',');
    return (intPart.startsWith('-') ? '-' : '') + formatted + decPart;
  }

  Widget _buildTradeSignal(
    BuildContext context,
    TradeSignalMessage msg,
    ChatController controller,
  ) {
    final isDark = _isDark(context);
    final hasPayloadData =
        msg.currentPrice.isNotEmpty ||
        msg.dayLow.isNotEmpty ||
        msg.dayHigh.isNotEmpty ||
        msg.openPrice.isNotEmpty;

    if (!hasPayloadData) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _buildRichMessageContent(msg.headline, isDark),
      );
    }

    final msgKey = msg.messageId.isNotEmpty
        ? msg.messageId
        : (msg.signalId.isNotEmpty ? msg.signalId : 'ts_${msg.instrument}');
    final hasOpenedTradingApp = _hasOpenedTradingApp(msg);
    final selectedAction = _selectedSignalActions[msgKey];
    final isDropdownExpanded = _expandedSignalDropdowns.contains(msgKey);

    final openPriceFormatted = _formatIndianCurrency(msg.openPrice);
    final currentPriceFormatted = _formatIndianCurrency(msg.currentPrice);
    final dayLowFormatted = _formatIndianCurrency(msg.dayLow);
    final dayHighFormatted = _formatIndianCurrency(msg.dayHigh);

    final gapNum = double.tryParse(msg.gapPercent) ?? 0.0;
    final changeNum = double.tryParse(msg.changePercent) ?? 0.0;
    final isGapDown = gapNum < 0;
    final isChangeDown = changeNum < 0;

    final lowNum = double.tryParse(msg.dayLow.replaceAll(',', '')) ?? 0.0;
    final highNum = double.tryParse(msg.dayHigh.replaceAll(',', '')) ?? 1.0;
    final currNum =
        double.tryParse(msg.currentPrice.replaceAll(',', '')) ?? lowNum;
    final diff = highNum - lowNum;
    final ratio = diff > 0 ? ((currNum - lowNum) / diff).clamp(0.0, 1.0) : 0.5;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildRichMessageContent(
            msg.headline.isNotEmpty ? msg.headline : 'Your Process Overview',
            isDark,
          ),
          const SizedBox(height: 12),

          // Top Process Overview Card
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E222A) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? Colors.white12 : const Color(0xFFE8E6F0),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(isDark ? 0.2 : 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Row (Icon + Symbol)
                Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Color(0xFF6C38FF), Color(0xFF4A22F4)],
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _avatarInitial(msg.tradingsymbol, msg.instrument),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      msg.tradingsymbol.isNotEmpty
                          ? msg.tradingsymbol
                          : msg.instrument,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _headlineText(isDark),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Two column stats container
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF15181E)
                        : const Color(0xFFFBFBFE),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDark ? Colors.white10 : const Color(0xFFEEECF6),
                    ),
                  ),
                  child: Row(
                    children: [
                      // Left Column (Opens At)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${msg.instrument} Opens At',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: _secondaryText(isDark),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              openPriceFormatted,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: _headlineText(isDark),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '(${gapNum >= 0 ? "+$gapNum%" : "$gapNum%"} ${isGapDown ? "Gap Down" : "Gap Up"})',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isGapDown
                                    ? const Color(0xFFE53935)
                                    : const Color(0xFF2E7D32),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Vertical Divider
                      Container(
                        width: 1,
                        height: 48,
                        color: isDark
                            ? Colors.white12
                            : const Color(0xFFE8E6F0),
                      ),
                      const SizedBox(width: 12),

                      // Right Column (Current Status)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Current Status',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: _secondaryText(isDark),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              currentPriceFormatted,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: _headlineText(isDark),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '(${changeNum >= 0 ? "+$changeNum%" : "$changeNum%"})',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isChangeDown
                                    ? const Color(0xFFE53935)
                                    : const Color(0xFF2E7D32),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Day Low / Current / Day High Text Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Day Low',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: _secondaryText(isDark),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          dayLowFormatted,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: _headlineText(isDark),
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          'Current',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: _secondaryText(isDark),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          currentPriceFormatted,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF208052),
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Day High',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: _secondaryText(isDark),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          dayHighFormatted,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: _headlineText(isDark),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Slider Track & Indicator Dots
                SizedBox(
                  height: 18,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final totalWidth = constraints.maxWidth;
                      final dotPos = (totalWidth * ratio).clamp(
                        6.0,
                        totalWidth - 6.0,
                      );

                      return Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          // Background base track
                          Container(
                            width: totalWidth,
                            height: 3,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white12
                                  : const Color(0xFFE2E0E9),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),

                          // Active progress track from low to current
                          Container(
                            width: dotPos,
                            height: 3,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF6C38FF), Color(0xFF208052)],
                              ),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),

                          // Left Dot (Low)
                          Positioned(
                            left: 0,
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark
                                    ? const Color(0xFF1E222A)
                                    : Colors.white,
                                border: Border.all(
                                  color: const Color(0xFF6C38FF),
                                  width: 2.5,
                                ),
                              ),
                            ),
                          ),

                          // Current Dot
                          Positioned(
                            left: dotPos - 6,
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark
                                    ? const Color(0xFF1E222A)
                                    : Colors.white,
                                border: Border.all(
                                  color: const Color(0xFF208052),
                                  width: 3,
                                ),
                              ),
                            ),
                          ),

                          // Right Dot (High)
                          Positioned(
                            right: 0,
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark
                                    ? const Color(0xFF1E222A)
                                    : Colors.white,
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white38
                                      : const Color(0xFFB8B6C4),
                                  width: 2.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          if (_showButtons(msg)) ...[
            const SizedBox(height: 18),

            // Mind Control Guard is Deactivated
            Text(
              'Mind Control Guard is Deactivated',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _headlineText(isDark),
              ),
            ),

            const SizedBox(height: 14),

            // 1. Open Trading APP
            Text(
              '1. Open Trading APP',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _headlineText(isDark),
              ),
            ),
            const SizedBox(height: 8),

            // Button: OPEN TRADING APP
            _tradePromptPrimaryButton(
              label: 'OPEN TRADING APP',
              enabled: true,
              onTap: () async {
                _markTradingAppOpened(msg);
                await _openTradingApp(msg, controller);
              },
            ),

            const SizedBox(height: 18),

            // 2. Select your Action
            Text(
              '2. Select your Action',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _headlineText(isDark),
              ),
            ),
            const SizedBox(height: 8),

            // Custom Action Dropdown
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF211D33)
                    : const Color(0xFFFAF9FF),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF7C3AED), width: 1.3),
              ),
              child: Column(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: hasOpenedTradingApp
                        ? () {
                            setState(() {
                              if (isDropdownExpanded) {
                                _expandedSignalDropdowns.remove(msgKey);
                              } else {
                                _expandedSignalDropdowns.add(msgKey);
                              }
                            });
                          }
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              selectedAction ?? 'Select an action',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: selectedAction != null
                                    ? _headlineText(isDark)
                                    : _secondaryText(isDark),
                              ),
                            ),
                          ),
                          Icon(
                            isDropdownExpanded
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            color: const Color(0xFF7C3AED),
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (isDropdownExpanded) ...[
                    const Divider(height: 1, color: Color(0xFFE2DCF7)),
                    // Option 1: Set Levels
                    InkWell(
                      onTap: () {
                        setState(() {
                          _selectedSignalActions[msgKey] = 'Set Levels';
                          _expandedSignalDropdowns.remove(msgKey);
                        });
                        _showSignalSetLevelsDialog(context, msg, controller);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.adjust_rounded,
                              color: Color(0xFF7C3AED),
                              size: 18,
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Set Levels',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (selectedAction == 'Set Levels')
                              const Icon(
                                Icons.check_rounded,
                                color: Color(0xFF7C3AED),
                                size: 18,
                              ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFE2DCF7)),
                    // Option 2: GTT
                    InkWell(
                      onTap: () {
                        setState(() {
                          _selectedSignalActions[msgKey] =
                              'GTT (Good Till Triggered)';
                          _expandedSignalDropdowns.remove(msgKey);
                        });
                        _showSignalGttDialog(context, msg, controller);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.access_time_rounded,
                              color: Color(0xFF7C3AED),
                              size: 18,
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'GTT (Good Till Triggered)',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (selectedAction == 'GTT' ||
                                selectedAction == 'GTT (Good Till Triggered)')
                              const Icon(
                                Icons.check_rounded,
                                color: Color(0xFF7C3AED),
                                size: 18,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: 18),
            _tradePromptPrimaryButton(
              label: selectedAction != null && selectedAction != 'Select Action'
                  ? selectedAction!
                  : 'Action Applied',
              icon: Icons.check_circle_outline_rounded,
              isCompleted: true,
              enabled: false,
            ),
          ],
        ],
      ),
    );
  }

  void _showSignalGttDialog(
    BuildContext context,
    TradeSignalMessage msg,
    ChatController controller,
  ) {
    final isDark = _isDark(context);
    final initialGtt = msg.currentPrice.trim().isNotEmpty
        ? msg.currentPrice.trim().replaceAll(',', '')
        : '';
    final gttController = TextEditingController(text: initialGtt);

    showChatFadeDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: _dialogBg(isDark),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 380),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Close button
              Align(
                alignment: Alignment.topRight,
                child: InkWell(
                  onTap: () => Navigator.pop(ctx),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      color: isDark ? Colors.white60 : AppColors.primary,
                      size: 24,
                    ),
                  ),
                ),
              ),

              // Center Icon
              Center(
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.primary.withOpacity(0.2)
                        : const Color(0xFFEDE9FE),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.gps_fixed_rounded,
                    color: AppColors.primary,
                    size: 30,
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Title
              Text(
                'You have selected Apply GTT',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _headlineText(isDark),
                ),
              ),
              const SizedBox(height: 6),

              // Subtitle
              Text(
                'Please enter the level at which you have already applied the GTT order on your trading app.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: _secondaryText(isDark),
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 18),

              // Current Level Box
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E222A)
                      : const Color(0xFFF6F5FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Current Level',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? Colors.white70
                            : const Color(0xFF10122D),
                      ),
                    ),
                    Text(
                      _formatIndianCurrency(msg.currentPrice),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Field Label
              Text(
                'GTT Applied Level',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _headlineText(isDark),
                ),
              ),
              const SizedBox(height: 8),

              // TextField
              TextField(
                controller: gttController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: _bubbleText(isDark),
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: isDark
                      ? const Color(0xFF1E222A)
                      : const Color(0xFFF7F6FB),
                  hintText: 'Enter the GTT applied level',
                  hintStyle: TextStyle(
                    color: isDark ? Colors.white38 : const Color(0xFFB0B0B8),
                    fontSize: 13,
                    fontWeight: FontWeight.normal,
                  ),
                  suffixIcon: const Icon(
                    Icons.trending_up_rounded,
                    color: AppColors.primary,
                    size: 22,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: isDark ? Colors.white12 : const Color(0xFFE2E0E9),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: isDark ? Colors.white12 : const Color(0xFFE2E0E9),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.primary,
                      width: 1.5,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Info note
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: isDark ? Colors.white60 : const Color(0xFF70717F),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'We will track this level and update you accordingly.',
                      style: TextStyle(
                        fontSize: 12,
                        color: _secondaryText(isDark),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Submit Button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: () async {
                    final val = gttController.text.trim();
                    if (val.isEmpty) {
                      AppToast.showToast('Please enter GTT trigger value');
                      return;
                    }
                    Navigator.pop(ctx);
                    await controller.submitTradeSignalGtt(
                      msg: msg,
                      gttPrice: val,
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Submit',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSignalSetLevelsDialog(
    BuildContext context,
    TradeSignalMessage msg,
    ChatController controller,
  ) {
    final isDark = _isDark(context);
    final initialUpper = msg.dayHigh.trim().isNotEmpty
        ? msg.dayHigh.trim().replaceAll(',', '')
        : '';
    final initialLower = msg.dayLow.trim().isNotEmpty
        ? msg.dayLow.trim().replaceAll(',', '')
        : '';
    final upperController = TextEditingController(text: initialUpper);
    final lowerController = TextEditingController(text: initialLower);
    final instrumentName = msg.tradingsymbol.isNotEmpty
        ? msg.tradingsymbol
        : (msg.instrument.isNotEmpty ? msg.instrument : 'Nifty 50');

    showChatFadeDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: _dialogBg(isDark),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 380),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Close button
              Align(
                alignment: Alignment.topRight,
                child: InkWell(
                  onTap: () => Navigator.pop(ctx),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      color: isDark ? Colors.white60 : AppColors.primary,
                      size: 24,
                    ),
                  ),
                ),
              ),

              // Center Bell Icon
              Center(
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.primary.withOpacity(0.2)
                        : const Color(0xFFEDE9FE),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.notifications_none_rounded,
                    color: AppColors.primary,
                    size: 32,
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Title
              Text(
                'Set Alert for $instrumentName',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _headlineText(isDark),
                ),
              ),
              const SizedBox(height: 6),

              // Subtitle
              Text(
                'Get notified when the index reaches your desired levels.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: _secondaryText(isDark),
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 18),

              // Current Level Box
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E222A)
                      : const Color(0xFFF6F5FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Current Level',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? Colors.white70
                            : const Color(0xFF10122D),
                      ),
                    ),
                    Text(
                      _formatIndianCurrency(msg.currentPrice),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Field 1: Upper Level Alert
              Text(
                'Upper Level Alert',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _headlineText(isDark),
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: upperController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: _bubbleText(isDark),
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: isDark
                      ? const Color(0xFF1E222A)
                      : const Color(0xFFF7F6FB),
                  hintText: 'Enter upper level',
                  hintStyle: TextStyle(
                    color: isDark ? Colors.white38 : const Color(0xFFB0B0B8),
                    fontSize: 13,
                    fontWeight: FontWeight.normal,
                  ),
                  suffixIcon: const Icon(
                    Icons.trending_up_rounded,
                    color: Color(0xFF208052),
                    size: 22,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: isDark ? Colors.white12 : const Color(0xFFE2E0E9),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: isDark ? Colors.white12 : const Color(0xFFE2E0E9),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.primary,
                      width: 1.5,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Field 2: Lower Level Alert
              Text(
                'Lower Level Alert',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _headlineText(isDark),
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: lowerController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: _bubbleText(isDark),
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: isDark
                      ? const Color(0xFF1E222A)
                      : const Color(0xFFF7F6FB),
                  hintText: 'Enter lower level',
                  hintStyle: TextStyle(
                    color: isDark ? Colors.white38 : const Color(0xFFB0B0B8),
                    fontSize: 13,
                    fontWeight: FontWeight.normal,
                  ),
                  suffixIcon: const Icon(
                    Icons.trending_down_rounded,
                    color: Color(0xFFCC3B4D),
                    size: 22,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: isDark ? Colors.white12 : const Color(0xFFE2E0E9),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: isDark ? Colors.white12 : const Color(0xFFE2E0E9),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.primary,
                      width: 1.5,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Submit Button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: () async {
                    final upperVal = upperController.text.trim();
                    final lowerVal = lowerController.text.trim();
                    if (upperVal.isEmpty || lowerVal.isEmpty) {
                      AppToast.showToast(
                        'Please enter both Upper and Lower values',
                      );
                      return;
                    }
                    Navigator.pop(ctx);
                    await controller.submitTradeSignalLevels(
                      msg: msg,
                      upperPrice: upperVal,
                      lowerPrice: lowerVal,
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Submit',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<InlineSpan> _parseFormattedSpans(
    String text,
    Color textColor, {
    double fontSize = 14,
  }) {
    final List<InlineSpan> spans = [];
    final tagRegex = RegExp(
      r'(?:<b\b[^>]*>(.*?)<\/b>|<strong>(.*?)<\/strong>|\*\*(.*?)\*\*|<i\b[^>]*>(.*?)<\/i>|<em>(.*?)<\/em>|\*(.*?)\*|<u\b[^>]*>(.*?)<\/u>|<[^>]+>)',
      caseSensitive: false,
      dotAll: true,
    );

    int lastMatchEnd = 0;
    for (final match in tagRegex.allMatches(text)) {
      if (match.start > lastMatchEnd) {
        final plain = text.substring(lastMatchEnd, match.start);
        if (plain.isNotEmpty) {
          spans.add(
            TextSpan(
              text: plain,
              style: TextStyle(
                fontSize: fontSize,
                color: textColor,
                fontWeight: FontWeight.normal,
                height: 1.4,
              ),
            ),
          );
        }
      }

      final bold = match.group(1) ?? match.group(2) ?? match.group(3);
      final italic = match.group(4) ?? match.group(5) ?? match.group(6);
      final underline = match.group(7);

      if (bold != null) {
        spans.add(
          TextSpan(
            text: bold.replaceAll(RegExp(r'<[^>]+>'), ''),
            style: TextStyle(
              fontSize: fontSize,
              color: textColor,
              fontWeight: FontWeight.w800,
              height: 1.4,
            ),
          ),
        );
      } else if (italic != null) {
        spans.add(
          TextSpan(
            text: italic.replaceAll(RegExp(r'<[^>]+>'), ''),
            style: TextStyle(
              fontSize: fontSize,
              color: textColor,
              fontStyle: FontStyle.italic,
              height: 1.4,
            ),
          ),
        );
      } else if (underline != null) {
        spans.add(
          TextSpan(
            text: underline.replaceAll(RegExp(r'<[^>]+>'), ''),
            style: TextStyle(
              fontSize: fontSize,
              color: textColor,
              decoration: TextDecoration.underline,
              height: 1.4,
            ),
          ),
        );
      }
      // Any other tag matched by `<[^>]+>` is safely stripped and not rendered as text

      lastMatchEnd = match.end;
    }

    if (lastMatchEnd < text.length) {
      final trailing = text.substring(lastMatchEnd);
      if (trailing.isNotEmpty) {
        spans.add(
          TextSpan(
            text: trailing,
            style: TextStyle(
              fontSize: fontSize,
              color: textColor,
              fontWeight: FontWeight.normal,
              height: 1.4,
            ),
          ),
        );
      }
    }

    return spans;
  }

  Widget _buildRichMessageContent(
    String rawText,
    bool isDark, {
    double fontSize = 14,
  }) {
    final primaryTextColor = isDark ? Colors.white : const Color(0xFF10122D);
    final normalized = rawText
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll(RegExp(r'<br\s*\/?>', caseSensitive: false), '\n')
        .replaceAll(
          RegExp(r'<\/?(?:p|div)\b[^>]*>', caseSensitive: false),
          '\n',
        )
        .replaceAll(r'\n', '\n');
    final lines = normalized.split('\n');
    final List<Widget> widgets = [];

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) {
        widgets.add(const SizedBox(height: 6));
        continue;
      }

      final isBullet = line.startsWith('•') || line.startsWith('-');

      if (isBullet) {
        final bulletText = line.replaceFirst(RegExp(r'^[•\-]\s*'), '');
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '•  ',
                  style: TextStyle(
                    fontSize: fontSize,
                    fontWeight: FontWeight.bold,
                    color: primaryTextColor,
                  ),
                ),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      children: _parseFormattedSpans(
                        bulletText,
                        primaryTextColor,
                        fontSize: fontSize,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: RichText(
              text: TextSpan(
                children: _parseFormattedSpans(
                  line,
                  primaryTextColor,
                  fontSize: fontSize,
                ),
              ),
            ),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  Widget _buildSimpleText(BuildContext context, SimpleTextMessage msg) {
    final isDark = _isDark(context);
    if (msg.isFromUser) {
      final timeLabel = _relativeMessageTime(msg.timestamp);
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.64,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IntrinsicWidth(
                child: Container(
                  constraints: const BoxConstraints(minWidth: 72),
                  margin: const EdgeInsets.only(bottom: 2),
                  padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF2B2440)
                        : const Color(0xFFF8F5FF),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF8F7BDD)
                          : const Color(0xFFB9A5FF),
                      width: 1.4,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        msg.text,
                        style: TextStyle(
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF252333),
                          fontSize: 15,
                        ),
                      ),
                      if (timeLabel.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            timeLabel,
                            style: TextStyle(
                              color: isDark
                                  ? Colors.white60
                                  : const Color(0xFF777184),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (msg.sendFailed) _buildSendFailureLabel(isDark),
              const SizedBox(height: 10),
            ],
          ),
        ),
      );
    }
    final animationKey = msg.animateResponse ? _responseAnimationKey(msg) : '';
    final shouldAnimate =
        msg.animateResponse && _animatedResponseKeys.add(animationKey);
    if (msg.animateResponse && !shouldAnimate) {
      _completedResponseKeys.add(animationKey);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 0),
      child: shouldAnimate
          ? _AnimatedChatResponse(
              text: msg.text,
              builder: (visibleText) =>
                  _buildRichMessageContent(visibleText, isDark),
              onComplete: () {
                if (!mounted) return;
                if (_completedResponseKeys.add(animationKey)) {
                  setState(() {});
                }
                _scheduleScrollToBottom();
              },
              onProgress: _scheduleScrollDuringTyping,
            )
          : _buildRichMessageContent(msg.text, isDark),
    );
  }

  Widget _buildVoiceMessage(BuildContext context, VoiceMessage msg) {
    final isDark = _isDark(context);
    final timeLabel = _relativeMessageTime(msg.timestamp);
    final minutes = msg.durationSeconds ~/ 60;
    final seconds = (msg.durationSeconds % 60).toString().padLeft(2, '0');
    return Align(
      alignment: msg.isFromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: msg.isFromUser
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 2),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: msg.isFromUser
                  ? (isDark ? const Color(0xFF2B2440) : const Color(0xFFF8F5FF))
                  : (isDark
                        ? const Color(0xFF2A2D35)
                        : const Color(0xFFF1F2F5)),
              border: msg.isFromUser
                  ? Border.all(
                      color: isDark
                          ? const Color(0xFF8F7BDD)
                          : const Color(0xFFB9A5FF),
                      width: 1.4,
                    )
                  : Border.all(
                      color: isDark ? Colors.white12 : const Color(0xFFE1E3E8),
                    ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: SizedBox(
              width: 139,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.mic_rounded,
                        color: msg.isFromUser
                            ? (isDark ? Colors.white : AppColors.primary)
                            : (isDark
                                  ? Colors.white70
                                  : const Color(0xFF626875)),
                        size: 20,
                      ),
                      const SizedBox(width: 9),
                      SizedBox(
                        width: 110,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              msg.text.trim().isEmpty
                                  ? 'Voice message'
                                  : msg.text,
                              style: TextStyle(
                                color: msg.isFromUser
                                    ? (isDark
                                          ? Colors.white
                                          : const Color(0xFF252333))
                                    : (isDark
                                          ? Colors.white
                                          : const Color(0xFF252833)),
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (msg.durationSeconds > 0)
                              Text(
                                '$minutes:$seconds',
                                style: TextStyle(
                                  color: msg.isFromUser
                                      ? (isDark
                                            ? Colors.white60
                                            : const Color(0xFF777184))
                                      : (isDark
                                            ? Colors.white60
                                            : const Color(0xFF777D88)),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (msg.isFromUser && timeLabel.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        timeLabel,
                        style: TextStyle(
                          color: isDark
                              ? Colors.white60
                              : const Color(0xFF777184),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (msg.sendFailed) _buildSendFailureLabel(isDark),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _buildSendFailureLabel(bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Text(
        'Sending failed',
        style: TextStyle(
          color: isDark ? const Color(0xFFFF8A80) : const Color(0xFFD32F2F),
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildAgentWithButton(
    BuildContext context,
    AgentWithButtonMessage msg,
  ) {
    final isDark = _isDark(context);
    final hasText = msg.text.trim().isNotEmpty;
    final rawLabel = msg.buttonLabel.trim();
    final label = rawLabel.isEmpty || rawLabel.toUpperCase().contains('PROCESS')
        ? 'CREATE MY MCT PROCESS'
        : rawLabel;

    Future<void> handleButtonTap() async {
      final upperLabel = label.toUpperCase();
      if (upperLabel.contains('PROCESS') ||
          upperLabel.contains('CREATE A PROCESS')) {
        final userId = Common.userData.value?.payload?.id?.toString();
        if (userId != null && userId.isNotEmpty) {
          final result = await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TradingProcessScreen(userId: userId),
            ),
          );
          if (result == true && Get.isRegistered<TradingProcessController>()) {
            await Get.find<TradingProcessController>().fetchProcess();
          }
          if (Get.isRegistered<ChatController>()) {
            await Get.find<ChatController>().loadMessages(refresh: true);
          }
        } else {
          widget.onMonkkTap?.call();
        }
      } else {
        widget.onMonkkTap?.call();
      }
    }

    final buttonWidget = _tradePromptPrimaryButton(
      label: label,
      icon: msg.actionTaken != null ? Icons.check_circle_outline_rounded : null,
      isCompleted: msg.actionTaken != null,
      enabled: msg.actionTaken == null,
      onTap: msg.actionTaken == null ? handleButtonTap : null,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasText) ...[
            _buildRichMessageContent(msg.text, isDark),
            const SizedBox(height: 12),
          ],
          buttonWidget,
        ],
      ),
    );
  }

  bool _isDeleteTradeAction(NewTradeOpportunityMessage msg) =>
      msg.action.toLowerCase() == 'delete';
  bool _isEditTradeAction(NewTradeOpportunityMessage msg) {
    final a = msg.action.toLowerCase();
    return a == 'edit' || a == 'editgtt';
  }

  bool _isEditTradeButton(NewTradeOpportunityMessage msg) {
    final btn = msg.buttonType.toLowerCase();
    return btn == 'edit_button' || btn == 'edit_gtt_button';
  }

  bool _isDeleteTradeButton(NewTradeOpportunityMessage msg) =>
      msg.buttonType.toLowerCase() == 'delete_button';

  /// A delete request bubble: the analyst's delete action, or a row the
  /// backend marked `delete_button` without repeating the action — which is
  /// how the watchlist delete request arrives.
  bool _isDeleteTrade(NewTradeOpportunityMessage msg) {
    if (_isDeleteTradeButton(msg)) return true;
    return _isDeleteTradeAction(msg) && msg.buttonType == 'open_app_button';
  }

  /// One of the three analyst requests that need the user to act in their
  /// trading app: Edit, Edit GTT or Delete.
  ///
  /// A watchlist user gets these as `button` rows carrying
  /// `is_watchlist_flow: true`, so they must be told apart from an ordinary
  /// watchlist trade signal, which keeps the ADD TO WATCHLIST prompt. Only
  /// the explicit markers count here: an ordinary signal that merely carries
  /// changed levels stays on the watchlist prompt exactly as before.
  bool _isAnalystActionRequest(NewTradeOpportunityMessage msg) {
    return _isEditTradeAction(msg) ||
        _isEditTradeButton(msg) ||
        _isDeleteTradeAction(msg) ||
        _isDeleteTradeButton(msg);
  }

  /// Whether the payload carries enough of an instrument to draw the trade
  /// card. Watchlist action requests can arrive with levels only.
  bool _hasTradeCardDetails(NewTradeOpportunityMessage msg) {
    return msg.tradeName.trim().isNotEmpty ||
        msg.tradeSymbol.trim().isNotEmpty ||
        msg.instrument.trim().isNotEmpty ||
        msg.contract.trim().isNotEmpty;
  }

  bool _isEditTrade(NewTradeOpportunityMessage msg) {
    // Delete rows can carry old SL/target history from the backend. That
    // history is informational and must not route the row into the
    // SL/Target Trailed edit UI.
    if (_isDeleteTradeAction(msg) || _isDeleteTradeButton(msg)) return false;
    if (_isEditTradeAction(msg)) return true;
    if (_isEditTradeButton(msg)) return true;
    if (msg.slChanged || msg.tpChanged) return true;
    if (msg.oldStopLoss.trim().isNotEmpty ||
        msg.oldTakeProfit.trim().isNotEmpty)
      return true;
    final b = msg.buttonType.toLowerCase();
    if (b.contains('edit')) return true;
    return false;
  }

  /// Edit / Edit GTT / Delete rows are separate action instances: an earlier
  /// action on the same trade (adding it to the watchlist, confirming
  /// execution) must not disable them. Only their own message id does.
  bool _isTradeActionRequest(NewTradeOpportunityMessage msg) =>
      _isEditTrade(msg) ||
      _isDeleteTradeAction(msg) ||
      _isDeleteTradeButton(msg);

  bool _isActionTaken(ChatMessage msg) {
    if (_chatController.isActionTakenFor(msg)) return true;
    final mId = msg.messageId.trim();
    if (mId.isNotEmpty && _actionTakenMessageIds.contains(mId)) return true;
    if (msg is NewTradeOpportunityMessage) {
      final tId = msg.tradeId.trim();
      if (!_isTradeActionRequest(msg) &&
          tId.isNotEmpty &&
          _actionTakenTradeIds.contains(tId)) {
        return true;
      }
    }
    if (msg is TradeExecutionPromptMessage) {
      final tId = msg.tradeData.tradeId.trim();
      if (!_isTradeActionRequest(msg.tradeData) &&
          tId.isNotEmpty &&
          _actionTakenTradeIds.contains(tId)) {
        return true;
      }
    }
    return false;
  }

  String _tradingAppStepKey(ChatMessage msg) {
    final messageId = msg.messageId.trim();
    if (messageId.isNotEmpty) return 'message:$messageId';
    if (msg is NewTradeOpportunityMessage && msg.tradeId.trim().isNotEmpty) {
      return 'trade:${msg.tradeId.trim()}';
    }
    if (msg is TradeExecutionPromptMessage &&
        msg.tradeData.tradeId.trim().isNotEmpty) {
      return 'trade:${msg.tradeData.tradeId.trim()}';
    }
    if (msg is AlertHitWithButtonMessage && msg.tradeId.trim().isNotEmpty) {
      return 'trade:${msg.tradeId.trim()}';
    }
    if (msg is TradeSignalMessage && msg.signalId.trim().isNotEmpty) {
      return 'trade:${msg.signalId.trim()}';
    }
    return '';
  }

  bool _hasOpenedTradingApp(ChatMessage msg) {
    final key = _tradingAppStepKey(msg);
    return key.isNotEmpty && _openedTradingAppMessageIds.contains(key);
  }

  void _markTradingAppOpened(ChatMessage msg) {
    final key = _tradingAppStepKey(msg);
    if (key.isEmpty) return;
    setState(() => _openedTradingAppMessageIds.add(key));
  }

  /// Opens the trading app, copying the broker-ready symbol first only when
  /// [copySymbol] is set.
  ///
  /// The symbol is only needed at the one step where the user has to find the
  /// instrument in their broker app — adding the trade to the watchlist. Every
  /// later event (GTT, edit, delete, target/SL hit, execution) acts on a trade
  /// the user already has on screen there, so copying and toasting again would
  /// be noise, and would clobber whatever the user has on their clipboard.
  Future<void> _openTradingApp(
    ChatMessage sourceMessage,
    ChatController controller, {
    bool copySymbol = false,
  }) async {
    if (copySymbol) {
      final formattedSymbol = _formattedSymbolFor(sourceMessage);
      if (formattedSymbol.isNotEmpty) {
        try {
          await Clipboard.setData(ClipboardData(text: formattedSymbol));
          await AppToast.showToast('Copied $formattedSymbol to clipboard');
        } catch (e) {
          debugPrint('[ChatScreen] Failed to copy formatted symbol: $e');
        }
      }
    }
    await controller.openTradingApp();
  }

  String _formattedSymbolFor(ChatMessage message) {
    if (message is NewTradeOpportunityMessage) {
      return message.formattedSymbol.trim();
    }
    if (message is TradeExecutionPromptMessage) {
      return message.tradeData.formattedSymbol.trim();
    }
    if (message is AlertHitWithButtonMessage) {
      final tradeSymbol = message.tradeData?.formattedSymbol.trim() ?? '';
      return tradeSymbol.isNotEmpty
          ? tradeSymbol
          : message.formattedSymbol.trim();
    }
    if (message is TradeSignalMessage) {
      return message.formattedSymbol.trim();
    }
    if (message is AiWaitingMessage) {
      return message.formattedSymbol.trim();
    }
    return '';
  }

  bool _sameTradeCardPrice(String a, String b) {
    final pa = double.tryParse(a.trim());
    final pb = double.tryParse(b.trim());
    if (pa != null && pb != null) return (pa - pb).abs() < 0.0000001;
    return a.trim() == b.trim();
  }

  bool _showButtons(ChatMessage msg) {
    final trade = msg is NewTradeOpportunityMessage
        ? msg
        : msg is TradeExecutionPromptMessage
        ? msg.tradeData
        : null;
    return !_isActionTaken(msg) &&
        (trade == null || !_chatController.isTradeExpired(trade));
  }

  String _tradeDeleteStepLine(int n, String api, String fallback) {
    final t = api.trim();
    if (t.isEmpty) return '$n. $fallback';
    if (RegExp(r'^\d+\.').hasMatch(t)) return t;
    return '$n. $t';
  }

  /// Whether a backend line is the "open your trading app" instruction, i.e.
  /// step 1, rather than the "tell me once it is done" line of step 2.
  ///
  /// The delete request can arrive as two rows (open_app_button then
  /// delete_button) or, in the watchlist flow, as a single delete_button row
  /// whose text is the open-the-app instruction.
  bool _readsAsOpenAppInstruction(String text) {
    final t = text.toLowerCase();
    return t.contains('open trading') ||
        t.contains('open your trading') ||
        t.contains('go to trading') ||
        t.contains('open the trading');
  }

  String _deleteTradeStep1Text(NewTradeOpportunityMessage msg) {
    final api = msg.apiMessage.trim();
    final isOwnStep1 =
        msg.buttonType == 'open_app_button' ||
        (msg.buttonType == 'delete_button' && _readsAsOpenAppInstruction(api));
    if (isOwnStep1 && api.isNotEmpty) {
      return _tradeDeleteStepLine(
        1,
        api,
        'Go to Trading APP and delete the Trade',
      );
    }
    return _tradeDeleteStepLine(
      1,
      '',
      'Go to Trading APP and delete the Trade',
    );
  }

  String _deleteTradeStep2Text(NewTradeOpportunityMessage msg) {
    final api = msg.apiMessage.trim();
    if (msg.buttonType == 'delete_button' &&
        api.isNotEmpty &&
        !_readsAsOpenAppInstruction(api)) {
      return _tradeDeleteStepLine(
        2,
        api,
        'Intimate me once you delete the Open Trade',
      );
    }
    return _tradeDeleteStepLine(
      2,
      '',
      'Intimate me once you delete the Open Trade',
    );
  }

  /// The one instruction line a watchlist delete request shows, unnumbered
  /// because there is only one step to take.
  String _deleteInstructionText(NewTradeOpportunityMessage msg) {
    final api = msg.apiMessage.trim();
    if (api.isNotEmpty && _readsAsOpenAppInstruction(api)) return api;
    return 'Go to Trading APP and delete the Trade';
  }

  /// Records the deletion against `delete/trade`, and for a watchlist / BM
  /// row opens the trading app too, since that row has a single button.
  ///
  /// The delete is posted first so the request is not cut short when the
  /// trading app takes the foreground.
  Future<void> _confirmTradeDeleted(
    NewTradeOpportunityMessage msg,
    ChatController controller, {
    required bool openTradingApp,
  }) async {
    final mId = msg.messageId.trim();
    final tId = msg.tradeId.trim();
    setState(() {
      if (mId.isNotEmpty) _actionTakenMessageIds.add(mId);
      if (tId.isNotEmpty) _actionTakenTradeIds.add(tId);
    });
    if (openTradingApp) _markTradingAppOpened(msg);
    await controller.acknowledgeTradeDeleted(msg);
    if (!mounted || !openTradingApp) return;
    await _openTradingApp(msg, controller);
  }

  Widget _buildNewTradeOpportunity(
    BuildContext context,
    NewTradeOpportunityMessage msg,
    ChatController controller,
  ) {
    // A watchlist trade signal keeps the ADD TO WATCHLIST prompt. An Edit,
    // Edit GTT or Delete request is an instruction to act in the trading
    // app, so it uses the same two-step UI as every other user.
    if (msg.isWatchlistFlow && !_isAnalystActionRequest(msg)) {
      return _buildAddToWatchlist(context, msg, controller);
    }
    // Delete is checked first: a `delete_button` row is a delete even when
    // it also carries the old SL/Target history.
    if (_isDeleteTrade(msg)) {
      return _buildTradeDeleteCombinedMessage(context, msg, controller);
    }
    if (_isEditTrade(msg)) {
      return _buildTradeEditCombinedMessage(context, msg, controller);
    }

    final hasExecutionPrompt = controller.messages.any(
      (message) =>
          message is TradeExecutionPromptMessage &&
          message.messageId == msg.messageId &&
          message.tradeData.tradeId == msg.tradeId,
    );
    final showDisabledActionFallback =
        _isActionTaken(msg) && !hasExecutionPrompt;

    // App-side 120-second trade countdown is disabled. The backend controls
    // whether a trade is still valid.

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTradeOpportunityCard(
            context,
            msg,
            showInvalidOverlay: controller.isTradeExpired(msg),
            hideMarketPrice:
                _isActionTaken(msg) || !_showButtons(msg) || _isEditTrade(msg),
          ),
          if (showDisabledActionFallback) ...[
            const SizedBox(height: 12),
            _tradePromptPrimaryButton(
              label: 'GTT / Levels Applied',
              icon: Icons.check_circle_outline_rounded,
              isCompleted: true,
              enabled: false,
            ),
          ],
        ],
      ),
    );
  }

  Widget _monkkSparkleIcon() {
    return const SizedBox.shrink();
  }

  /// Invalid card + cross + both steps and buttons in one bubble (open_app / delete_button).
  Widget _buildTradeDeleteCombinedMessage(
    BuildContext context,
    NewTradeOpportunityMessage msg,
    ChatController controller,
  ) {
    final isDark = _isDark(context);
    final stepStyle = TextStyle(
      fontSize: 13,
      color: _headlineText(isDark),
      height: 1.35,
    );
    final titleStyle = TextStyle(
      color: _headlineText(isDark),
      fontSize: 14,
      fontWeight: FontWeight.bold,
    );
    // Watchlist / BM: one button that deletes and opens the app.
    final singleButton = msg.isWatchlistFlow;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Trade recommendation invalid — please delete this trade',
            style: titleStyle,
          ),
          const SizedBox(height: 8),
          // Drawn only when the payload carries the instrument; a watchlist
          // delete request can arrive with the trade id alone.
          if (_hasTradeCardDetails(msg)) ...[
            _buildTradeOpportunityCard(
              context,
              msg,
              showInvalidOverlay: true,
              hideMarketPrice: true,
            ),
            const SizedBox(height: 16),
          ],
          // Watchlist / BM uses the same padlock line as the rest of its flow;
          // every other user keeps the plain heading.
          if (singleButton)
            _watchlistGuardBanner(isDark)
          else
            Text('Mind Control Guard is Deactivated', style: titleStyle),
          const SizedBox(height: 12),
          // A watchlist / BM user gets one button: the single tap records the
          // deletion and opens the trading app. Everyone else keeps the two
          // numbered steps.
          if (singleButton) ...[
            Text(_deleteInstructionText(msg), style: stepStyle),
            const SizedBox(height: 8),
          ] else ...[
            Text(_deleteTradeStep1Text(msg), style: stepStyle),
            const SizedBox(height: 8),
            _tradePromptPrimaryButton(
              label: 'Open Trading APP',
              enabled: _showButtons(msg),
              onTap: () {
                _markTradingAppOpened(msg);
                _openTradingApp(msg, controller);
              },
            ),
            const SizedBox(height: 14),
            Text(_deleteTradeStep2Text(msg), style: stepStyle),
            const SizedBox(height: 8),
          ],
          _tradePromptPrimaryButton(
            // Watchlist / BM states the outcome in the same voice as
            // "ENTRY LEVEL IS HIT AT …". There is no price to name here.
            label: singleButton ? 'TRADE DELETED' : 'Trade Deleted',
            icon: !_showButtons(msg)
                ? Icons.check_circle_outline_rounded
                : (singleButton ? Icons.delete_outline_rounded : null),
            isCompleted: !_showButtons(msg),
            enabled:
                _showButtons(msg) &&
                (singleButton || _hasOpenedTradingApp(msg)),
            onTap: () => unawaited(
              _confirmTradeDeleted(
                msg,
                controller,
                openTradingApp: singleButton,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The single level an edit moved, for the watchlist button label.
  ///
  /// Empty when the request changed more than one level, since no one price
  /// describes it, and the label then just names what was trailed.
  String _watchlistEditedLevel(
    NewTradeOpportunityMessage msg, {
    required bool isGttEdit,
  }) {
    // A GTT edit moves the trigger, which rides in on the entry field.
    if (isGttEdit) return _formatTradeCardPrice(msg.entryRange.trim());
    if (msg.slChanged && msg.tpChanged) return '';
    if (msg.tpChanged) return _formatTradeCardPrice(msg.frr.trim());
    // SL is the default subject of a trail request.
    return _formatTradeCardPrice(msg.stopLoss.trim());
  }

  /// Target / SL hit button label.
  ///
  /// Watchlist / BM states the outcome and the price in the same voice as
  /// "ENTRY LEVEL IS HIT AT …", so the whole flow reads alike. Every other
  /// alert keeps the label the backend sent.
  String _hitButtonLabel(AlertHitWithButtonMessage msg) {
    if (!msg.isWatchlistFlow) return msg.buttonLabel;

    final String outcome;
    if (msg.isSlHit) {
      outcome = 'STOP LOSS IS HIT';
    } else if (msg.isTargetHit) {
      outcome = 'TARGET IS HIT';
    } else {
      outcome = msg.buttonLabel.toUpperCase();
    }

    final price = _formatTradeCardPrice(msg.targetHitPrice.trim());
    return price.isEmpty ? outcome : '$outcome AT $price';
  }

  /// The levels an edit request carries, for the case where the payload has
  /// no instrument to draw a trade card from. Only the fields the analyst
  /// actually changed are listed, as `entry_changed` / `sl_changed` /
  /// `tp_changed` report them.
  Widget _editedLevelsSummary(NewTradeOpportunityMessage msg, bool isDark) {
    final rows = <({String label, String value})>[
      if (msg.entryChanged && msg.entryRange.trim().isNotEmpty)
        (label: 'New Entry', value: msg.entryRange.trim()),
      if (msg.slChanged && msg.stopLoss.trim().isNotEmpty)
        (label: 'New Stop Loss', value: msg.stopLoss.trim()),
      if (msg.tpChanged && msg.frr.trim().isNotEmpty)
        (label: 'New Target', value: msg.frr.trim()),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.primary.withValues(alpha: 0.16)
            : const Color(0xFFF4F2FE),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final row in rows) ...[
            if (row != rows.first) const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    row.label,
                    style: TextStyle(
                      fontSize: 13,
                      color: _secondaryText(isDark),
                    ),
                  ),
                ),
                Text(
                  row.value,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _headlineText(isDark),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Edit flow bubble: SL Edited + trade card + backend message + two buttons.
  Widget _buildTradeEditCombinedMessage(
    BuildContext context,
    NewTradeOpportunityMessage msg,
    ChatController controller,
  ) {
    final isDark = _isDark(context);
    final stepStyle = TextStyle(
      fontSize: 13,
      color: _headlineText(isDark),
      height: 1.35,
    );
    final titleStyle = TextStyle(
      color: _headlineText(isDark),
      fontSize: 14,
      fontWeight: FontWeight.bold,
    );
    final isGttEdit =
        msg.buttonType == 'edit_gtt_button' ||
        msg.action.toLowerCase() == 'editgtt';
    String titlePrefix = 'SL';
    if (!isGttEdit) {
      if (msg.slChanged && msg.tpChanged) {
        titlePrefix = 'SL and Target';
      } else if (msg.tpChanged) {
        titlePrefix = 'Target';
      }
    }
    final cardTitle = isGttEdit ? 'GTT Edited' : '$titlePrefix Edited';
    final backendText = msg.apiMessage.trim().isNotEmpty
        ? msg.apiMessage.trim()
        : (isGttEdit
              ? 'Open Trading App and update your pending GTT order.'
              : 'Open Trading App and Trail your $titlePrefix to reduce risk.');
    final step2Text = isGttEdit
        ? '2. Intimate me once you update the GTT'
        : '2. Intimate me once you Trail your $titlePrefix';
    // Watchlist / BM: one button that confirms the edit and opens the app.
    final singleButton = msg.isWatchlistFlow;
    // Watchlist / BM names what moved and the level it moved to, in the same
    // uppercase voice as "ENTRY LEVEL IS HIT AT …" — but with "TO", since an
    // edit moves a level to a new value where a hit happens at one.
    // Everyone else keeps the sentence-case label.
    final editedLevel = _watchlistEditedLevel(msg, isGttEdit: isGttEdit);
    final watchlistLabel = isGttEdit
        ? 'GTT UPDATED'
        : '${titlePrefix.toUpperCase()} TRAILED';
    final btnLabel = singleButton
        ? (editedLevel.isEmpty
              ? watchlistLabel
              : '$watchlistLabel TO $editedLevel')
        : (isGttEdit ? 'GTT Updated' : '$titlePrefix Trailed');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(cardTitle, style: titleStyle),
          const SizedBox(height: 8),
          // The card needs an instrument to be worth drawing; a watchlist
          // edit request can arrive with the new levels alone.
          if (_hasTradeCardDetails(msg)) ...[
            _buildTradeOpportunityCard(
              context,
              msg,
              showInvalidOverlay: false,
              hideMarketPrice: true,
            ),
            const SizedBox(height: 16),
          ] else ...[
            _editedLevelsSummary(msg, isDark),
            const SizedBox(height: 16),
          ],
          // Watchlist / BM uses the same padlock line as the rest of its flow;
          // every other user keeps the plain heading.
          if (singleButton)
            _watchlistGuardBanner(isDark)
          else
            Text('Mind Control Guard is Deactivated', style: titleStyle),
          const SizedBox(height: 12),
          // A watchlist / BM user gets one button: the levels are already in
          // the payload, so the single tap records the edit and opens the
          // trading app. Everyone else keeps the two numbered steps.
          if (singleButton) ...[
            Text(backendText, style: stepStyle),
            const SizedBox(height: 8),
          ] else ...[
            Text(
              _tradeDeleteStepLine(1, backendText, backendText),
              style: stepStyle,
            ),
            const SizedBox(height: 8),
            _tradePromptPrimaryButton(
              label: 'Open Trading APP',
              enabled: _showButtons(msg),
              onTap: () {
                _markTradingAppOpened(msg);
                _openTradingApp(msg, controller);
              },
            ),
            const SizedBox(height: 14),
            Text(step2Text, style: stepStyle),
            const SizedBox(height: 8),
          ],
          _tradePromptPrimaryButton(
            label: btnLabel,
            icon: !_showButtons(msg)
                ? Icons.check_circle_outline_rounded
                : (singleButton
                      ? (isGttEdit
                            ? Icons.edit_note_rounded
                            : Icons.swap_vert_rounded)
                      : null),
            isCompleted: !_showButtons(msg),
            enabled:
                _showButtons(msg) &&
                (singleButton || _hasOpenedTradingApp(msg)),
            onTap: () => _confirmTradeEdit(
              context,
              msg,
              controller,
              isGttEdit: isGttEdit,
            ),
          ),
        ],
      ),
    );
  }

  /// Refreshes this card's market price once per chat visit, in the background.
  ///
  /// Called only from the branch that actually shows the CMP badge, so cards
  /// that hide the price (completed, edited, invalid, delete requests) never
  /// hit the live-price endpoint. The fetch is silent: the card keeps showing
  /// the price it already has until the new one lands, so the display never
  /// flips back to "Getting live price".
  void _ensureLivePriceFetch(NewTradeOpportunityMessage msg) {
    if (msg.tradeId.trim().isEmpty) return;
    if (!_livePriceFetchedKeys.add(_livePriceFetchKey(msg))) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_chatController.refreshTradeLivePrice(msg, silent: true));
    });
  }

  String _livePriceFetchKey(NewTradeOpportunityMessage msg) =>
      '${msg.messageId}|${msg.tradeId.trim()}';

  /// Tap handler for the badge's refresh icon. Unlike the automatic refresh
  /// this one is visible: the icon keeps spinning until the new price is on
  /// the card (or the fetch fails, which is toasted).
  Future<void> _manualLivePriceRefresh(NewTradeOpportunityMessage msg) async {
    final key = _livePriceFetchKey(msg);
    if (_manualLivePriceRefreshKeys.contains(key)) return;
    setState(() => _manualLivePriceRefreshKeys.add(key));
    try {
      await _chatController.refreshTradeLivePrice(msg);
    } finally {
      if (mounted) {
        setState(() => _manualLivePriceRefreshKeys.remove(key));
      } else {
        _manualLivePriceRefreshKeys.remove(key);
      }
    }
  }

  /// Clock time the shown market price was fetched at, e.g. `10:42 AM`.
  /// Empty when the backend sent no usable timestamp.
  String _livePriceTimeLabel(NewTradeOpportunityMessage msg) {
    final fetchedAt = parseChatTimestamp(msg.userLivePriceFetchedAt);
    if (fetchedAt == null) return '';
    final local = fetchedAt.toLocal();
    final hour = local.hour == 0
        ? 12
        : (local.hour > 12 ? local.hour - 12 : local.hour);
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  Widget _buildTradeOpportunityCard(
    BuildContext context,
    NewTradeOpportunityMessage msg, {
    required bool showInvalidOverlay,
    bool hideMarketPrice = false,
  }) {
    final isDark = _isDark(context);

    final isEdit = _isEditTrade(msg);
    final isActionCompleted =
        _isActionTaken(msg) || msg.actionTaken != null || !_showButtons(msg);

    final effectiveHideMarketPrice =
        hideMarketPrice ||
        isActionCompleted ||
        showInvalidOverlay ||
        _isDeleteTradeAction(msg) ||
        isEdit;

    final cardBorder = isDark
        ? AppColors.primary.withOpacity(.4)
        : Colors.grey.shade300;
    final shadowColor = isDark
        ? Colors.black.withOpacity(0.35)
        : Colors.black.withOpacity(0.08);

    final tradeName = msg.tradeName.trim().isNotEmpty
        ? msg.tradeName.trim()
        : msg.instrument;
    final tradeSymbol = msg.tradeSymbol.trim().isNotEmpty
        ? msg.tradeSymbol.trim()
        : msg.contract;
    // Keep the existing CMP visibility rules intact. In particular,
    // action_taken=1 hides the CMP section as it did before live-price data.
    final showMarketPriceBadge = !effectiveHideMarketPrice;
    if (showMarketPriceBadge) {
      _ensureLivePriceFetch(msg);
    }

    final inner = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tradeSignalHeader(isDark),
        Divider(
          height: 18,
          color: isDark ? Colors.white12 : Colors.grey.shade300,
          thickness: 1,
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: AppColors.primary.withOpacity(0.2),
              child: Text(
                tradeName.isEmpty ? '?' : tradeName[0].toUpperCase(),
                style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tradeName,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.grey.shade800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tradeSymbol,
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark ? Colors.white70 : Colors.grey.shade700,
                    ),
                  ),
                ],
              ),
            ),
            if (msg.directionLabel.isNotEmpty) ...[
              const SizedBox(width: 8),
              _signalBadge(msg),
            ],
          ],
        ),
        const SizedBox(height: 16),
        _buildTradeTimeline(
          context,
          msg,
          hideMarketPrice: effectiveHideMarketPrice,
          showOldNew: isEdit,
        ),
        if (showMarketPriceBadge) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: _BlinkingCurrentPriceBadge(
              price: msg.hasUserLivePrice
                  ? _formatTradeCardPrice(msg.userLivePrice)
                  : '',
              isFetching: !msg.hasUserLivePrice,
              timeLabel: _livePriceTimeLabel(msg),
              // Only a tap spins the icon. A background refresh must leave the
              // badge exactly as it is.
              isRefreshing:
                  msg.tradeId.trim().isNotEmpty &&
                  (!msg.hasUserLivePrice ||
                      _manualLivePriceRefreshKeys.contains(
                        _livePriceFetchKey(msg),
                      )),
              // The refresh control only appears once a price is on screen —
              // there is nothing to refresh while the first fetch is still
              // running, and the badge itself is hidden wherever the CMP is
              // not shown at all.
              onRefresh: msg.hasUserLivePrice && msg.tradeId.trim().isNotEmpty
                  ? () => unawaited(_manualLivePriceRefresh(msg))
                  : null,
            ),
          ),
        ],
      ],
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [Colors.black, Colors.white.withOpacity(.002)]
              : [Colors.white, Colors.white],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cardBorder),
        boxShadow: [
          BoxShadow(
            color: shadowColor,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: showInvalidOverlay
          ? Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                inner,
                Positioned.fill(
                  child: CustomPaint(
                    painter: _InvalidTradeCrossPainter(isDark: isDark),
                  ),
                ),
              ],
            )
          : inner,
    );
  }

  /// BUY / SELL pill shown at the top-right of a trade card.
  Widget _signalBadge(NewTradeOpportunityMessage msg) {
    final isSell = msg.isSellSignal;
    final color = isSell ? const Color(0xFFDC2626) : const Color(0xFF16A34A);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        msg.directionLabel,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget _buildTradeTimeline(
    BuildContext context,
    NewTradeOpportunityMessage msg, {
    bool hideMarketPrice = false,
    bool showOldNew = false,
  }) {
    final isDark = _isDark(context);
    const dotRadius = 6.0;
    final labels = ['SL', 'Entry', 'Target'];
    final newRaw = [msg.stopLoss, msg.entryRange, msg.frr];
    final oldRaw = showOldNew
        ? [
            msg.slChanged ? msg.oldStopLoss : '',
            '',
            msg.tpChanged ? msg.oldTakeProfit : '',
          ]
        : const ['', '', ''];
    final values = newRaw.map(_formatTradeCardPrice).toList();
    final showOld = List<bool>.generate(3, (i) {
      final old = oldRaw[i].trim();
      return old.isNotEmpty && !_sameTradeCardPrice(old, newRaw[i]);
    });
    final hasAnyOld = showOld.contains(true);

    double parseNumeric(String raw) {
      final matches = RegExp(r'[\d.]+').allMatches(raw);
      final nums = matches
          .map((m) => double.tryParse(m.group(0) ?? ''))
          .whereType<double>()
          .toList();
      if (nums.isEmpty) return 0.0;
      final sum = nums.fold<double>(0.0, (a, b) => a + b);
      return sum / nums.length;
    }

    final numeric = [
      parseNumeric(msg.stopLoss),
      parseNumeric(msg.entryRange),
      parseNumeric(msg.frr),
    ];
    final minV = numeric.reduce((a, b) => a < b ? a : b);
    final maxV = numeric.reduce((a, b) => a > b ? a : b);
    final denom = (maxV - minV).abs();

    // LTP must come from the user-specific live-price response. Do not place
    // the older trade current_price/rtt on the timeline while the fetch is
    // still pending; the CMP badge shows the loading state instead.
    final livePrice = msg.userLivePrice.trim();
    final hasCurrent = !hideMarketPrice && livePrice.isNotEmpty;
    final currentNumeric = hasCurrent ? parseNumeric(livePrice) : null;

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final w = constraints.maxWidth;
        final usableW = w.clamp(0.0, double.infinity);

        List<double> fractions;
        if (denom < 0.000001) {
          fractions = const [0.0, 0.5, 1.0];
        } else {
          fractions = numeric
              .map((v) => ((v - minV) / denom).clamp(0.0, 1.0))
              .toList();
        }

        final lW = hasAnyOld ? 64.0 : 56.0;
        const minGap = 2.0;

        List<double> lx = List.generate(3, (i) => usableW * fractions[i]);
        lx = _spreadTimelineAnchorsByPrice(lx, numeric, lW + minGap, w);

        double? lxCurrent;
        if (hasCurrent && currentNumeric != null) {
          if (denom < 0.000001) {
            lxCurrent = usableW * 0.5;
          } else {
            final frac = ((currentNumeric - minV) / denom).clamp(0.0, 1.0);
            lxCurrent = usableW * frac;
          }
        }

        return Column(
          children: [
            SizedBox(
              height: 28,
              child: Stack(
                children: List.generate(3, (i) {
                  double left;
                  if (i == 0) {
                    left = lx[i].clamp(0.0, w - lW);
                  } else if (i == 2) {
                    left = (lx[i] - lW).clamp(0.0, w - lW);
                  } else {
                    left = (lx[i] - lW / 2).clamp(0.0, w - lW);
                  }

                  return Positioned(
                    left: left,
                    width: lW,
                    child: Align(
                      alignment: i == 0
                          ? Alignment.centerLeft
                          : (i == 2 ? Alignment.centerRight : Alignment.center),
                      child: Text(
                        labels[i],
                        textAlign: i == 0
                            ? TextAlign.left
                            : (i == 2 ? TextAlign.right : TextAlign.center),
                        style: TextStyle(
                          height: 1.1,
                          fontSize: 11,
                          color: isDark ? Colors.white60 : Colors.grey.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 2),
            if (lxCurrent != null)
              SizedBox(
                height: 16,
                width: w,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: (lxCurrent - 22).clamp(0.0, w - 44),
                      width: 44,
                      top: 0,
                      child: const Text(
                        'LTP',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                          height: 1,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            SizedBox(
              height: dotRadius * 2 + 4,
              width: w,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: dotRadius,
                    height: 2,
                    child: CustomPaint(
                      size: Size(w, 2),
                      painter: _DottedLinePainter(isDark: isDark),
                    ),
                  ),
                  ...List.generate(3, (i) {
                    return Positioned(
                      left: (lx[i] - dotRadius).clamp(0.0, w - dotRadius * 2),
                      top: 1,
                      child: Container(
                        width: dotRadius * 2,
                        height: dotRadius * 2,
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white38
                              : const Color(0xFF616161),
                          shape: BoxShape.circle,
                        ),
                      ),
                    );
                  }),
                  if (lxCurrent != null)
                    Positioned(
                      left: (lxCurrent - dotRadius).clamp(
                        0.0,
                        w - dotRadius * 2,
                      ),
                      top: 1,
                      child: Tooltip(
                        message: 'Current market price (LTP)',
                        child: Container(
                          width: dotRadius * 2,
                          height: dotRadius * 2,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: hasAnyOld ? 42 : 32,
              child: Stack(
                children: List.generate(3, (i) {
                  double left;
                  if (i == 0) {
                    left = lx[i].clamp(0.0, w - lW);
                  } else if (i == 2) {
                    left = (lx[i] - lW).clamp(0.0, w - lW);
                  } else {
                    left = (lx[i] - lW / 2).clamp(0.0, w - lW);
                  }

                  final align = i == 0
                      ? Alignment.centerLeft
                      : (i == 2 ? Alignment.centerRight : Alignment.center);
                  final textAlign = i == 0
                      ? TextAlign.left
                      : (i == 2 ? TextAlign.right : TextAlign.center);
                  final cross = i == 0
                      ? CrossAxisAlignment.start
                      : (i == 2
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.center);

                  return Positioned(
                    left: left,
                    width: lW,
                    child: Align(
                      alignment: align,
                      child: showOld[i]
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: cross,
                              children: [
                                Text(
                                  _formatTradeCardPrice(oldRaw[i]),
                                  textAlign: textAlign,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    height: 1.1,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? Colors.white38
                                        : Colors.grey.shade500,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                                Text(
                                  values[i],
                                  textAlign: textAlign,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    height: 1.1,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF424242),
                                  ),
                                ),
                              ],
                            )
                          : Text(
                              values[i],
                              textAlign: textAlign,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                height: 1.1,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF424242),
                              ),
                            ),
                    ),
                  );
                }),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildImageStyleTimeline(
    BuildContext context,
    NewTradeOpportunityMessage msg,
  ) {
    return _buildTradeTimeline(context, msg);
  }

  Widget _buildTradeExecutionPrompt(
    BuildContext context,
    TradeExecutionPromptMessage msg,
    ChatController controller,
  ) {
    return _buildTradeExecutedBlock(
      context,
      msg.tradeData,
      controller,
      text: msg.text,
      sourceMessage: msg,
    );
  }

  Widget _buildTradeExecutedBlock(
    BuildContext context,
    NewTradeOpportunityMessage msg,
    ChatController controller, {
    String? text,
    ChatMessage? sourceMessage,
  }) {
    final isDark = _isDark(context);
    if (controller.isTradeExpired(msg)) return const SizedBox.shrink();
    final actionSource = sourceMessage ?? msg;
    final bodyStyle = TextStyle(fontSize: 14, color: _headlineText(isDark));
    final stepStyle = TextStyle(
      fontSize: 13,
      color: _headlineText(isDark),
      height: 1.35,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildRichMessageContent(text ?? 'Trading App is unlocked.', isDark),
          if (_showButtons(actionSource)) ...[
            const SizedBox(height: 14),
            Text('1. Go to Trading APP and apply Levels', style: stepStyle),
            const SizedBox(height: 8),
            _tradePromptPrimaryButton(
              label: 'Open Trading APP',
              enabled: true,
              onTap: () {
                _markTradingAppOpened(actionSource);
                _openTradingApp(actionSource, controller);
              },
            ),
            const SizedBox(height: 14),
            Text('2. Intimate me once you apply the GTT', style: stepStyle),
            const SizedBox(height: 8),
            _tradePromptPrimaryButton(
              label: 'GTT / Levels Applied',
              enabled: _hasOpenedTradingApp(actionSource),
              onTap: () => _showGttDialog(context, msg, controller),
            ),
          ] else ...[
            const SizedBox(height: 14),
            _tradePromptPrimaryButton(
              label: 'GTT / Levels Applied',
              icon: Icons.check_circle_outline_rounded,
              isCompleted: true,
              enabled: false,
            ),
          ],
        ],
      ),
    );
  }

  Widget _tradePromptPrimaryButton({
    required String label,
    IconData? icon,
    FutureOr<void> Function()? onTap,
    bool enabled = true,
    bool interactive = true,
    bool isCompleted = false,

    /// Pass a per-message key to get a spinner and double-tap protection
    /// while [onTap] is awaiting. Omit it to keep the old behaviour.
    String? busyKey,
  }) {
    final isDark = _isDark(context);
    final isBusy = busyKey != null && _busyButtonKeys.contains(busyKey);
    const primaryColor = Color(0xFF2B4BF2);
    final isEffectivelyActive = enabled && !isCompleted;
    final borderColor = isEffectivelyActive
        ? primaryColor
        : (isDark ? const Color(0xFF333A48) : const Color(0xFFD1D5DB));
    final textColor = isEffectivelyActive
        ? primaryColor
        : (isDark ? const Color(0xFF6B7280) : const Color(0xFF94A3B8));
    final iconColor = textColor;
    IconData getFallbackIcon() {
      final l = label.toUpperCase();
      if (isCompleted) return Icons.check_circle_outline_rounded;
      if (l.contains('PROCESS') || l.contains('CREATE'))
        return Icons.add_circle_outline_rounded;
      if (l.contains('OPEN') || l.contains('TRADING APP') || l.contains('APP'))
        return Icons.open_in_new_rounded;
      if (l.contains('GTT') || l.contains('LEVELS') || l.contains('APPLIED'))
        return Icons.check_circle_outline_rounded;
      if (l.contains('DELETE')) return Icons.delete_outline_rounded;
      if (l.contains('TRAIL') || l.contains('SL'))
        return Icons.trending_up_rounded;
      if (l.contains('SCORE') ||
          l.contains('DMT') ||
          l.contains('ANALYSIS') ||
          l.contains('VIEW'))
        return Icons.analytics_outlined;
      if (l.contains('HIT') || l.contains('TARGET')) return Icons.flag_outlined;
      return Icons.check_circle_outline_rounded;
    }

    final effectiveIcon = isCompleted
        ? Icons.check_circle_outline_rounded
        : (icon ?? getFallbackIcon());

    final child = Container(
      width: double.infinity,
      height: 44,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E222A) : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor, width: 1.8),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isBusy)
            SizedBox(
              width: 17,
              height: 17,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(iconColor),
              ),
            )
          else
            Icon(effectiveIcon, size: 19, color: iconColor),
          const SizedBox(width: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: textColor,
              fontWeight: FontWeight.w800,
              fontSize: 14,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );

    final canTap =
        interactive && isEffectivelyActive && onTap != null && !isBusy;
    return SizedBox(
      width: double.infinity,
      // Listener-based, so the InkWell below keeps its ripple and its tap.
      child: PressableScale(
        enabled: canTap,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: canTap
              ? InkWell(
                  onTap: () {
                    if (_enforceMindControlOnClick()) return;
                    final action = onTap;
                    if (action == null) return;
                    _runButtonAction(busyKey ?? '', action);
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: child,
                )
              : child,
        ),
      ),
    );
  }

  void _showGttDialog(
    BuildContext context,
    NewTradeOpportunityMessage msg,
    ChatController controller,
  ) {
    final isDark = _isDark(context);
    final useExtendedFields = controller.shouldUseExtendedGttInputs();
    final gttPriceController = TextEditingController(
      text: ChatController.getDefaultGttPrice(msg.entryRange),
    );
    final stopLossController = TextEditingController(text: msg.stopLoss);
    final takeProfitController = TextEditingController(text: msg.frr);

    showChatFadeDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: _dialogBg(isDark),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 380),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Close button
              Align(
                alignment: Alignment.topRight,
                child: InkWell(
                  onTap: () => Navigator.pop(ctx),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      color: isDark ? Colors.white60 : AppColors.primary,
                      size: 24,
                    ),
                  ),
                ),
              ),

              // Center Icon
              Center(
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.primary.withOpacity(0.2)
                        : const Color(0xFFEDE9FE),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.gps_fixed_rounded,
                    color: AppColors.primary,
                    size: 30,
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Title
              Text(
                'You have selected Apply GTT',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _headlineText(isDark),
                ),
              ),
              const SizedBox(height: 6),

              // Subtitle
              Text(
                'Please enter the level at which you have already applied the GTT order on your trading app.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: _secondaryText(isDark),
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 18),

              // Current Level Box
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E222A)
                      : const Color(0xFFF6F5FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Current Level',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? Colors.white70
                            : const Color(0xFF10122D),
                      ),
                    ),
                    Text(
                      _formatIndianCurrency(
                        ChatController.getDefaultGttPrice(msg.entryRange),
                      ),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Fields
              if (!useExtendedFields) ...[
                Text(
                  'GTT Applied Level',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _headlineText(isDark),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: gttPriceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: _bubbleText(isDark),
                  ),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: isDark
                        ? const Color(0xFF1E222A)
                        : const Color(0xFFF7F6FB),
                    hintText: 'Enter the GTT applied level',
                    hintStyle: TextStyle(
                      color: isDark ? Colors.white38 : const Color(0xFFB0B0B8),
                      fontSize: 13,
                      fontWeight: FontWeight.normal,
                    ),
                    suffixIcon: const Icon(
                      Icons.trending_up_rounded,
                      color: AppColors.primary,
                      size: 22,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: isDark
                            ? Colors.white12
                            : const Color(0xFFE2E0E9),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: isDark
                            ? Colors.white12
                            : const Color(0xFFE2E0E9),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: AppColors.primary,
                        width: 1.5,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                  ),
                ),
              ] else ...[
                _popupField('GTT is set at', gttPriceController, '', isDark),
                const SizedBox(height: 12),
                _popupField('Stop Loss', stopLossController, '', isDark),
                const SizedBox(height: 12),
                _popupField('Target', takeProfitController, '', isDark),
              ],
              const SizedBox(height: 12),

              // Info note
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: isDark ? Colors.white60 : const Color(0xFF70717F),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'We will track this level and update you accordingly.',
                      style: TextStyle(
                        fontSize: 12,
                        color: _secondaryText(isDark),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Submit Button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: () async {
                    final val = gttPriceController.text.trim();
                    if (val.isEmpty) {
                      AppToast.showToast('Please enter GTT trigger value');
                      return;
                    }
                    Navigator.pop(ctx);
                    await controller.createGttAlert(
                      msg,
                      gttPriceController.text,
                      stopLoss: useExtendedFields
                          ? stopLossController.text
                          : null,
                      takeProfit: useExtendedFields
                          ? takeProfitController.text
                          : null,
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Submit',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Which levels an edit request is about. A GTT edit can move the entry as
  /// well; a normal edit only ever touches SL / target, and a request with no
  /// flags at all falls back to the stop loss, as it always has.
  ///
  /// Shared by the popup and the watchlist submit so the two cannot drift.
  ({bool entry, bool sl, bool tp}) _editedFieldsOf(
    NewTradeOpportunityMessage msg, {
    required bool isGttEdit,
  }) {
    final hasFlags = msg.entryChanged || msg.slChanged || msg.tpChanged;
    if (isGttEdit) {
      return (
        entry: msg.entryChanged || !hasFlags,
        sl: msg.slChanged,
        tp: msg.tpChanged,
      );
    }
    return (
      entry: false,
      sl: msg.slChanged || !msg.tpChanged,
      tp: msg.tpChanged,
    );
  }

  /// Posts an Edit / Edit GTT confirmation using the levels the analyst
  /// already sent, so the user is never asked to retype them.
  ///
  /// Returns false when the payload carries no level to send.
  Future<bool> _submitEditFromPayload(
    NewTradeOpportunityMessage msg,
    ChatController controller, {
    required bool isGttEdit,
  }) async {
    final fields = _editedFieldsOf(msg, isGttEdit: isGttEdit);
    final entry = fields.entry ? msg.entryRange.trim() : '';
    final sl = fields.sl ? msg.stopLoss.trim() : '';
    final tp = fields.tp ? msg.frr.trim() : '';
    if (entry.isEmpty && sl.isEmpty && tp.isEmpty) return false;

    await controller.acknowledgeSlTrailed(
      msg,
      newEntry: entry.isEmpty ? null : entry,
      newSl: sl.isEmpty ? null : sl,
      newTp: tp.isEmpty ? null : tp,
      isGttEdit: isGttEdit,
    );
    return true;
  }

  /// Step 2 of an Edit / Edit GTT request.
  ///
  /// A watchlist / BM user is never asked to type the levels: the analyst
  /// already sent them, so the confirmation is posted straight from the
  /// payload. Everyone else gets the popup, exactly as before.
  void _confirmTradeEdit(
    BuildContext context,
    NewTradeOpportunityMessage msg,
    ChatController controller, {
    required bool isGttEdit,
  }) {
    if (msg.isWatchlistFlow) {
      unawaited(
        _confirmWatchlistEdit(context, msg, controller, isGttEdit: isGttEdit),
      );
      return;
    }
    _showTrailSlDialog(context, msg, controller);
  }

  /// The watchlist / BM edit request has a single button, so one tap does both
  /// halves of the job: it records the edit and then opens the trading app.
  ///
  /// The edit is posted first so the request is not cut short when the trading
  /// app takes the foreground.
  Future<void> _confirmWatchlistEdit(
    BuildContext context,
    NewTradeOpportunityMessage msg,
    ChatController controller, {
    required bool isGttEdit,
  }) async {
    _markTradingAppOpened(msg);
    final submitted = await _submitEditFromPayload(
      msg,
      controller,
      isGttEdit: isGttEdit,
    );
    if (!mounted) return;
    if (!submitted) {
      // Nothing to send, so ask rather than dead-end the user on a request
      // whose payload carries no levels.
      _showTrailSlDialog(context, msg, controller);
      return;
    }
    await _openTradingApp(msg, controller);
  }

  /// First letter for an avatar badge. Watchlist edit/delete requests can
  /// arrive without a symbol, so an empty value must not crash the dialog.
  String _avatarInitial(String primary, [String fallback = '']) {
    for (final value in [primary, fallback]) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) return trimmed.substring(0, 1).toUpperCase();
    }
    return '•';
  }

  void _showTrailSlDialog(
    BuildContext context,
    NewTradeOpportunityMessage msg,
    ChatController controller,
  ) {
    final isDark = _isDark(context);
    final isGttEdit =
        msg.buttonType == 'edit_gtt_button' ||
        msg.action.toLowerCase() == 'editgtt';

    String dialogTitle = 'Trail Stop Loss';
    if (isGttEdit) {
      dialogTitle = 'Update GTT';
    } else if (msg.slChanged && msg.tpChanged) {
      dialogTitle = 'Update SL and Target';
    } else if (msg.tpChanged) {
      dialogTitle = 'Update Target';
    }

    // A GTT edit can change Entry, SL and/or Target. Only the fields the
    // analyst actually changed are asked for and sent; when the backend
    // flags nothing, the entry is asked for as before.
    final edited = _editedFieldsOf(msg, isGttEdit: isGttEdit);
    final askGttEntry = isGttEdit && edited.entry;
    final askGttSl = isGttEdit && edited.sl;
    final askGttTp = isGttEdit && edited.tp;

    final slController = TextEditingController(text: msg.stopLoss);
    final tpController = TextEditingController(text: msg.frr);
    final gttController = TextEditingController(text: msg.entryRange);
    showChatFadeDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: _dialogBg(isDark),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 380),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Close button
              Align(
                alignment: Alignment.topRight,
                child: InkWell(
                  onTap: () => Navigator.pop(ctx),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      color: isDark ? Colors.white60 : AppColors.primary,
                      size: 24,
                    ),
                  ),
                ),
              ),

              // Center Icon
              Center(
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.primary.withOpacity(0.2)
                        : const Color(0xFFEDE9FE),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.tune_rounded,
                    color: AppColors.primary,
                    size: 30,
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Title
              Text(
                dialogTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _headlineText(isDark),
                ),
              ),
              const SizedBox(height: 6),

              // Subtitle
              Text(
                'Please update your trade parameters.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: _secondaryText(isDark),
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 18),

              // Instrument / Trade Info Box
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E222A)
                      : const Color(0xFFF6F5FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: AppColors.primary.withOpacity(0.15),
                      child: Text(
                        _avatarInitial(msg.tradeName, msg.instrument),
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (msg.tradeName.trim().isNotEmpty
                                    ? msg.tradeName.trim()
                                    : msg.instrument)
                                .toUpperCase(),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: _bubbleText(isDark),
                            ),
                          ),
                          Text(
                            msg.tradeSymbol.trim().isNotEmpty
                                ? msg.tradeSymbol.trim()
                                : msg.contract,
                            style: TextStyle(
                              fontSize: 12,
                              color: _secondaryText(isDark),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              if (isGttEdit) ...[
                if (askGttEntry)
                  _popupField('New GTT', gttController, '', isDark),
                if (askGttEntry && askGttSl) const SizedBox(height: 12),
                if (askGttSl)
                  _popupField('New Stop Loss', slController, '', isDark),
                if ((askGttEntry || askGttSl) && askGttTp)
                  const SizedBox(height: 12),
                if (askGttTp)
                  _popupField('New Target', tpController, '', isDark),
              ] else ...[
                if (edited.sl)
                  _popupField('New Stop Loss', slController, '', isDark),
                if (edited.sl && edited.tp) const SizedBox(height: 12),
                if (edited.tp)
                  _popupField('New Target', tpController, '', isDark),
              ],
              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: () async {
                    final vGtt = gttController.text.trim();
                    final vSl = slController.text.trim();
                    final vTp = tpController.text.trim();
                    Navigator.pop(ctx);
                    if (isGttEdit) {
                      // Only the levels the analyst changed are sent; the
                      // API keeps the rest of the GTT as it is.
                      await controller.acknowledgeSlTrailed(
                        msg,
                        newEntry: askGttEntry ? vGtt : null,
                        newSl: askGttSl ? vSl : null,
                        newTp: askGttTp ? vTp : null,
                        isGttEdit: true,
                      );
                    } else {
                      await controller.acknowledgeSlTrailed(
                        msg,
                        newSl: edited.sl ? vSl : null,
                        newTp: edited.tp ? vTp : null,
                      );
                    }
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Submit',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTradeTimelineForEdit(
    BuildContext context,
    NewTradeOpportunityMessage msg,
  ) {
    return _buildTradeTimeline(context, msg, showOldNew: true);
  }

  void _showTradeParamsPopup(
    BuildContext context,
    NewTradeOpportunityMessage msg,
    ChatController controller,
  ) {
    final isDark = _isDark(context);
    // From API: entry_price, stop_loss, take_profit
    final entryPriceController = TextEditingController(text: msg.entryRange);
    final stopLossController = TextEditingController(text: msg.stopLoss);
    final takeProfitController = TextEditingController(text: msg.frr);

    showChatFadeDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: _dialogBg(isDark),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 380),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Close button
              Align(
                alignment: Alignment.topRight,
                child: InkWell(
                  onTap: () => Navigator.pop(ctx),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      color: isDark ? Colors.white60 : AppColors.primary,
                      size: 24,
                    ),
                  ),
                ),
              ),

              // Center Icon
              Center(
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.primary.withOpacity(0.2)
                        : const Color(0xFFEDE9FE),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.candlestick_chart_rounded,
                    color: AppColors.primary,
                    size: 30,
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Title
              Text(
                'Trade Details',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _headlineText(isDark),
                ),
              ),
              const SizedBox(height: 6),

              // Subtitle
              Text(
                'Please verify and submit trade levels.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: _secondaryText(isDark),
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 18),

              // Instrument Box
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E222A)
                      : const Color(0xFFF6F5FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      msg.instrument.isNotEmpty ? msg.instrument : msg.contract,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? Colors.white70
                            : const Color(0xFF10122D),
                      ),
                    ),
                    Text(
                      msg.contract,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _popupField(
                'Entry Price',
                entryPriceController,
                '${msg.lotNumbers.length > 1 ? msg.lotNumbers[1] : 1} Lots',
                isDark,
              ),
              const SizedBox(height: 12),
              _popupField(
                'Stop Loss',
                stopLossController,
                '${msg.lotNumbers.isNotEmpty ? msg.lotNumbers[0] : 1} Lots',
                isDark,
              ),
              const SizedBox(height: 12),
              _popupField(
                'Take Profit',
                takeProfitController,
                '${msg.lotNumbers.length > 2 ? msg.lotNumbers[2] : 1} Lots',
                isDark,
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: isDark ? Colors.white60 : const Color(0xFF70717F),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '1 lot is preferred to be under RTT mode',
                      style: TextStyle(
                        fontSize: 12,
                        color: _secondaryText(isDark),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: _fieldBorder(isDark)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            color: _headlineText(isDark),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          await controller.submitTradeExecuted(
                            msg: msg,
                            entryPrice: entryPriceController.text,
                            stopLoss: stopLossController.text,
                            takeProfit: takeProfitController.text,
                          );
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text(
                          'Submit',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _popupField(
    String label,
    TextEditingController controller,
    String suffix,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: _headlineText(isDark),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: _bubbleText(isDark),
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: _fieldFill(isDark),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: _fieldBorder(isDark)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: _fieldBorder(isDark)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.primary,
                      width: 1.5,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            if (suffix.isNotEmpty) ...[
              const SizedBox(width: 10),
              Text(
                suffix,
                style: TextStyle(fontSize: 13, color: _tertiaryText(isDark)),
              ),
            ],
          ],
        ),
      ],
    );
  }

  void _showTargetHitConfirmDialog(
    BuildContext context,
    AlertHitWithButtonMessage msg,
    ChatController controller,
  ) {
    final rawPrice = msg.targetHitPrice.trim();
    final initialPrice = rawPrice.isNotEmpty
        ? _formatTradeCardPrice(rawPrice)
        : '';

    showChatFadeDialog(
      context: context,
      builder: (ctx) => _TargetHitConfirmDialog(
        msg: msg,
        controller: controller,
        initialPrice: initialPrice,
      ),
    );
  }

  Widget _buildAlertHitWithButton(
    BuildContext context,
    AlertHitWithButtonMessage msg,
    ChatController controller,
  ) {
    final isDark = _isDark(context);

    // Watchlist flow replaces the three-button GTT-hit flow with a single
    // button that submits the trade directly. Every other alert, and any GTT
    // hit without the flag, keeps the original behaviour below.
    if (msg.isWatchlistFlow && msg.isGttHit) {
      return _buildWatchlistEntryHit(context, msg, controller);
    }

    // A watchlist SL or target hit is dressed like the entry hit above it —
    // tinted alert card, padlock line, crosshair button — so the three hit
    // steps of the flow look the same. Every other alert is untouched.
    final isWatchlistHit = msg.isWatchlistFlow;
    final mark = _hitCardMark(msg);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: isWatchlistHit
            ? CrossAxisAlignment.stretch
            : CrossAxisAlignment.start,
        children: [
          if (isWatchlistHit) ...[
            _hitAlertCard(
              _hitCardText(msg),
              isDark,
              icon: mark.icon,
              accent: mark.accent,
            ),
            const SizedBox(height: 12),
            _watchlistGuardBanner(isDark),
            const SizedBox(height: 14),
          ] else ...[
            _buildRichMessageContent(msg.text, isDark),
            const SizedBox(height: 12),
          ],
          if (msg.isGttHit) ...[
            _tradePromptPrimaryButton(
              label: 'Open Trading APP',
              enabled: _showButtons(msg),
              onTap: () {
                _markTradingAppOpened(msg);
                _openTradingApp(msg, controller);
              },
            ),
            const SizedBox(height: 10),
          ],
          _tradePromptPrimaryButton(
            label: _hitButtonLabel(msg),
            icon: !_showButtons(msg)
                ? Icons.check_circle_outline_rounded
                // Same crosshair the entry-hit button carries.
                : isWatchlistHit
                ? Icons.gps_fixed_rounded
                : (msg.isSlHit
                      ? Icons.error_outline_rounded
                      : Icons.flag_outlined),
            isCompleted: !_showButtons(msg),
            enabled:
                _showButtons(msg) &&
                (!msg.isGttHit || _hasOpenedTradingApp(msg)),
            busyKey: 'alert-confirm-${msg.messageId}-${msg.tradeId}',
            // Returns the future for branches that hit the network, so the
            // button can show a spinner for the whole round trip. The branches
            // that only open a dialog return nothing on purpose: there is no
            // request in flight yet, so a spinner would be a lie.
            onTap: () {
              final setupType =
                  ApiConfig.activeSetupType ??
                  Common.userData.value?.payload?.tradingSetupType ??
                  'own_setup';
              final isZenoAi = setupType == 'zeno_ai_signals';

              // A GTT hit is checked first. The backend can stamp
              // `button_type: trade_executed` on it, and that must not route it
              // into the single-price target/SL confirmation: the entry hit is
              // where the full trade levels are verified. `isSlHit` and
              // `isTargetHit` are both defined as `!isGttHit && …`, so no
              // target or SL hit can be caught here.
              if (msg.isGttHit) {
                if (isZenoAi && msg.tradeData != null) {
                  _showTradeParamsPopup(context, msg.tradeData!, controller);
                } else {
                  _showTargetHitConfirmDialog(context, msg, controller);
                }
                return null;
              } else if (msg.buttonType == 'trade_executed' || msg.isSlHit) {
                // Watchlist flow confirms target and SL hits straight from the
                // payload price, with no "at what price" popup, and the same
                // tap opens the trading app. Every non-watchlist alert still
                // asks, and keeps its separate open-app step.
                if (msg.isWatchlistFlow) {
                  return _acknowledgeHitWithoutPopup(
                    msg,
                    controller,
                    openTradingApp: true,
                  );
                }
                _showTargetHitConfirmDialog(context, msg, controller);
                return null;
              }
              return controller.onTradeExecuted();
            },
          ),
          if (msg.isGttHit &&
              msg.tradeData != null &&
              (ApiConfig.activeSetupType ??
                      Common.userData.value?.payload?.tradingSetupType ??
                      'own_setup') ==
                  'zeno_ai_signals') ...[
            const SizedBox(height: 10),
            _tradePromptPrimaryButton(
              label: 'GTT Missed',
              enabled: _showButtons(msg) && _hasOpenedTradingApp(msg),
              busyKey: 'gtt-missed-${msg.messageId}-${msg.tradeId}',
              onTap: () => controller.acknowledgeGttMissed(msg),
            ),
          ],
        ],
      ),
    );
  }

  /// Confirms a target or SL hit using the price already in the payload,
  /// skipping the confirmation popup.
  ///
  /// Submits exactly the value the popup would have prefilled — [targetHitPrice]
  /// is already resolved per hit type — so the backend sees the same request
  /// either way.
  ///
  /// The watchlist flow shows one button for this step, so that single tap also
  /// opens the trading app the user picked: the hit still has to be squared off
  /// there. The confirmation is posted first so the request is not cut short
  /// when the trading app takes the foreground.
  Future<void> _acknowledgeHitWithoutPopup(
    AlertHitWithButtonMessage msg,
    ChatController controller, {
    bool openTradingApp = false,
  }) async {
    final rawPrice = msg.targetHitPrice.trim();
    if (rawPrice.isEmpty) {
      // No price to submit, so fall back to asking rather than sending a
      // request the controller would reject.
      _showTargetHitConfirmDialog(context, msg, controller);
      return;
    }
    if (openTradingApp) _markTradingAppOpened(msg);
    final confirmed = await controller.acknowledgeTradeExecuted(
      msg,
      hitPrice: _formatTradeCardPrice(rawPrice),
    );
    if (!mounted || !openTradingApp || !confirmed) return;
    await _openTradingApp(msg, controller);
  }

  /// Watchlist-flow GTT hit: one button, no popup.
  ///
  /// Reached only when [AlertHitWithButtonMessage.isWatchlistFlow] is set on a
  /// GTT hit, so the normal flow is untouched.
  Widget _buildWatchlistEntryHit(
    BuildContext context,
    AlertHitWithButtonMessage msg,
    ChatController controller,
  ) {
    final isDark = _isDark(context);
    // The backend applied the levels itself after the user let the GTT hit
    // sit unanswered (push `watchlist_auto_levels`). Nothing left to confirm.
    final autoApplied = controller.isWatchlistLevelsAutoApplied(msg);
    final isDone = autoApplied || !_showButtons(msg);
    final hitPrice = msg.targetHitPrice.trim();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _hitAlertCard(_hitCardText(msg), isDark),
          const SizedBox(height: 12),
          // Below the card for this message only; the watchlist trade message
          // still leads with it.
          _watchlistGuardBanner(isDark),
          const SizedBox(height: 14),
          _tradePromptPrimaryButton(
            label: hitPrice.isEmpty
                ? 'ENTRY LEVEL IS HIT'
                : 'ENTRY LEVEL IS HIT AT $hitPrice',
            icon: isDone
                ? Icons.check_circle_outline_rounded
                : Icons.gps_fixed_rounded,
            isCompleted: isDone,
            // No "Open Trading APP" step here, so the button must not wait on
            // one the way the standard GTT-hit button does.
            enabled: !isDone,
            busyKey: 'entry-hit-${msg.messageId}-${msg.tradeId}',
            onTap: () => _submitWatchlistEntryHit(context, msg, controller),
          ),
        ],
      ),
    );
  }

  /// Submits the trade using exactly the values that would have prefilled the
  /// parameters popup, without showing it, then opens the trading app.
  ///
  /// This step has a single button, so one tap does both halves of the job:
  /// the entry hit is recorded and the user lands in the trading app they
  /// selected, where the position still has to be managed. The submit is
  /// posted first so the request is not cut short when the trading app takes
  /// the foreground.
  Future<void> _submitWatchlistEntryHit(
    BuildContext context,
    AlertHitWithButtonMessage msg,
    ChatController controller,
  ) async {
    final trade = msg.tradeData;
    if (trade == null) {
      // No trade payload to submit. Fall back to the existing confirmation
      // dialog rather than leaving the button doing nothing.
      _showTargetHitConfirmDialog(context, msg, controller);
      return;
    }

    _markTradingAppOpened(msg);
    final submitted = await controller.submitTradeExecuted(
      msg: trade,
      entryPrice: trade.entryRange,
      stopLoss: trade.stopLoss,
      takeProfit: trade.frr,
    );
    if (!mounted || !submitted) return;

    final messageId = msg.messageId.trim();
    final tradeId = trade.tradeId.trim();
    setState(() {
      if (messageId.isNotEmpty) _actionTakenMessageIds.add(messageId);
      if (tradeId.isNotEmpty) _actionTakenTradeIds.add(tradeId);
    });
    await _openTradingApp(msg, controller);
  }

  Widget _buildTradeExecuted(
    BuildContext context,
    TradeExecutedMessage msg,
    ChatController controller,
  ) {
    final isDark = _isDark(context);
    final stepStyle = TextStyle(
      fontSize: 13,
      color: _headlineText(isDark),
      height: 1.35,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildRichMessageContent(msg.text, isDark),
          if (_showButtons(msg)) ...[
            const SizedBox(height: 14),
            Text('1. Go to Trading APP and apply Levels', style: stepStyle),
            const SizedBox(height: 8),
            _tradePromptPrimaryButton(
              label: 'Open Trading APP',
              enabled: true,
              onTap: () {
                _markTradingAppOpened(msg);
                _openTradingApp(msg, controller);
              },
            ),
            const SizedBox(height: 14),
            Text('2. Intimate me once you apply the GTT', style: stepStyle),
            const SizedBox(height: 8),
            _tradePromptPrimaryButton(
              label: msg.buttonLabel,
              enabled: _hasOpenedTradingApp(msg),
              onTap: () {
                controller.markActionTaken(messageId: msg.messageId);
                AppToast.showToast('Thanks for confirming');
              },
            ),
          ] else ...[
            const SizedBox(height: 14),
            _tradePromptPrimaryButton(
              label: msg.buttonLabel,
              icon: Icons.check_circle_outline_rounded,
              isCompleted: true,
              enabled: false,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInput(
    BuildContext context,
    ChatController controller,
    TextEditingController textController,
  ) {
    final isDark = _isDark(context);

    if (_isRecording) {
      return _buildListeningVoiceInput(isDark);
    }

    if (_hasVoiceRecording && !_isSendingVoice) {
      return _buildReadyVoiceInput(isDark, controller);
    }

    if (_isRecording && !_isSendingVoice) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        color: _bottomBarBg(isDark),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E222A) : const Color(0xFFF3F0FF),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark ? const Color(0xFF2C3240) : const Color(0xFFE2DCF7),
            ),
          ),
          child: Row(
            children: [
              GestureDetector(
                onTap: _cancelRecording,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    Icons.close,
                    color: isDark ? Colors.white70 : Colors.grey.shade700,
                    size: 22,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: AudioWaveVisualizer(
                  amplitude: _currentAmplitude,
                  barCount: 26,
                  height: 32,
                  barWidth: 3.2,
                  activeColor: AppColors.primary,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _formatVoiceTime(_maxVoiceRecordingSeconds - _recordingSeconds),
                style: TextStyle(
                  color: isDark ? Colors.white70 : const Color(0xFF555463),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _stopRecording,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF2C3240)
                        : Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.square_rounded,
                      color: isDark ? Colors.white : Colors.grey.shade800,
                      size: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _stopRecording,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.arrow_upward_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_hasVoiceRecording && !_isSendingVoice) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        color: _bottomBarBg(isDark),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E222A) : const Color(0xFFF3F0FF),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark ? const Color(0xFF2C3240) : const Color(0xFFE2DCF7),
            ),
          ),
          child: Row(
            children: [
              GestureDetector(
                onTap: _deleteVoiceRecording,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    Icons.delete_outline_rounded,
                    color: isDark ? Colors.white70 : Colors.grey.shade700,
                    size: 22,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: AudioWaveVisualizer(
                  amplitude: _currentAmplitude,
                  barCount: 26,
                  height: 32,
                  barWidth: 3.2,
                  activeColor: AppColors.primary,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _formatVoiceTime(_recordingSeconds),
                style: TextStyle(
                  color: _secondaryText(isDark),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => _sendVoiceRecording(controller),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.arrow_upward_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      color: _bottomBarBg(isDark),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E222A) : const Color(0xFFF3F0FF),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDark ? const Color(0xFF2C3240) : const Color(0xFFE2DCF7),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: textController,
                minLines: 1,
                maxLines: 5,
                keyboardType: TextInputType.multiline,
                style: TextStyle(
                  color: _bubbleText(isDark),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
                decoration: InputDecoration(
                  hintText: "What's going in your mind?",
                  hintStyle: TextStyle(
                    color: isDark ? Colors.white38 : const Color(0xFF70717F),
                    fontSize: 14,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                ),
                onSubmitted: (text) {
                  _sendTextMessage(controller, text);
                },
              ),
            ),
            const SizedBox(width: 4),
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: GestureDetector(
                onTap: _startRecording,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  child: Icon(
                    Icons.mic_none_rounded,
                    color: isDark ? Colors.white70 : const Color(0xFF70717F),
                    size: 22,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: GestureDetector(
                onTap: () {
                  _sendTextMessage(controller, textController.text);
                },
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.arrow_upward_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVoiceStateShell({required bool isDark, required Widget child}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      color: _bottomBarBg(isDark),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E222A) : const Color(0xFFF3F0FF),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDark ? const Color(0xFF2C3240) : const Color(0xFFE2DCF7),
          ),
        ),
        child: child,
      ),
    );
  }

  Widget _buildListeningVoiceInput(bool isDark) {
    final remainingSeconds = (_maxVoiceRecordingSeconds - _recordingSeconds)
        .clamp(0, 20);
    return _buildVoiceStateShell(
      isDark: isDark,
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                SizedBox(
                  width: 58,
                  height: 28,
                  child: AudioWaveVisualizer(
                    amplitude: _currentAmplitude == 0
                        ? 0.45
                        : _currentAmplitude,
                    barCount: 7,
                    height: 28,
                    barWidth: 3.2,
                    activeColor: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Listening...',
                  style: TextStyle(
                    color: _bubbleText(isDark),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  remainingSeconds.toString(),
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          _voiceCircleButton(
            onTap: _deleteVoiceRecording,
            backgroundColor: isDark
                ? const Color(0xFF30333A)
                : const Color(0xFFE9E9ED),
            child: Icon(
              Icons.delete_outline_rounded,
              color: isDark ? Colors.white70 : const Color(0xFF66666F),
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          _voiceCircleButton(
            onTap: _stopRecording,
            backgroundColor: AppColors.primary,
            size: 38,
            child: const Icon(
              Icons.stop_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReadyVoiceInput(bool isDark, ChatController controller) {
    return _buildVoiceStateShell(
      isDark: isDark,
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                _voiceCircleButton(
                  onTap: () {},
                  backgroundColor: Colors.transparent,
                  borderColor: AppColors.primary,
                  size: 34,
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Ready to send',
                  style: TextStyle(
                    color: _bubbleText(isDark),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          _voiceCircleButton(
            onTap: _deleteVoiceRecording,
            backgroundColor: isDark
                ? const Color(0xFF30333A)
                : const Color(0xFFE9E9ED),
            child: Icon(
              Icons.delete_outline_rounded,
              color: isDark ? Colors.white70 : const Color(0xFF66666F),
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          _voiceCircleButton(
            onTap: () => _sendVoiceRecording(controller),
            backgroundColor: AppColors.primary,
            size: 38,
            child: const Icon(
              Icons.arrow_upward_rounded,
              color: Colors.white,
              size: 19,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedChatResponse extends StatefulWidget {
  const _AnimatedChatResponse({
    required this.text,
    required this.builder,
    this.onComplete,
    this.onProgress,
  });

  final String text;
  final Widget Function(String visibleText) builder;
  final VoidCallback? onComplete;
  final VoidCallback? onProgress;

  @override
  State<_AnimatedChatResponse> createState() => _AnimatedChatResponseState();
}

class _AnimatedChatResponseState extends State<_AnimatedChatResponse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  List<int> _wordEndOffsets = const <int>[];
  int _lastReportedVisibleEnd = -1;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onComplete?.call();
      }
    });
    _startAnimation();
  }

  @override
  void didUpdateWidget(covariant _AnimatedChatResponse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _startAnimation();
  }

  void _startAnimation() {
    _lastReportedVisibleEnd = -1;
    _wordEndOffsets = RegExp(
      r'\S+\s*',
    ).allMatches(widget.text).map((match) => match.end).toList(growable: false);
    final durationMs = (_wordEndOffsets.length * 105).clamp(800, 6000).toInt();
    _controller.duration = Duration(milliseconds: durationMs);
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final visibleWords = (_controller.value * _wordEndOffsets.length)
            .ceil()
            .clamp(0, _wordEndOffsets.length);
        final visibleEnd = visibleWords == 0
            ? 0
            : _wordEndOffsets[visibleWords - 1];

        if (visibleEnd != _lastReportedVisibleEnd) {
          _lastReportedVisibleEnd = visibleEnd;
          widget.onProgress?.call();
        }

        // Use a subtle fade on one stable child. This avoids the old/new
        // layout overlap that caused the chat to flicker during auto-scroll.
        return TweenAnimationBuilder<double>(
          key: ValueKey<int>(visibleEnd),
          tween: Tween<double>(begin: 0.94, end: 1),
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: widget.builder(widget.text.substring(0, visibleEnd)),
          builder: (context, opacity, child) =>
              Opacity(opacity: opacity, child: child),
        );
      },
    );
  }
}

class _TargetHitConfirmDialog extends StatefulWidget {
  const _TargetHitConfirmDialog({
    required this.msg,
    required this.controller,
    required this.initialPrice,
  });

  final AlertHitWithButtonMessage msg;
  final ChatController controller;
  final String initialPrice;

  @override
  State<_TargetHitConfirmDialog> createState() =>
      _TargetHitConfirmDialogState();
}

class _TargetHitConfirmDialogState extends State<_TargetHitConfirmDialog> {
  late final TextEditingController _priceController;

  @override
  void initState() {
    super.initState();
    _priceController = TextEditingController(text: widget.initialPrice);
  }

  @override
  void dispose() {
    _priceController.dispose();
    super.dispose();
  }

  void _onConfirm() {
    final price = _priceController.text.trim();
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.acknowledgeTradeExecuted(widget.msg, hitPrice: price);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dialogBg = isDark ? const Color(0xFF1E222A) : Colors.white;
    final titleColor = isDark ? Colors.white : const Color(0xFF10122D);
    final bodyColor = isDark ? Colors.white70 : const Color(0xFF70717F);
    final fieldFill = isDark
        ? const Color(0xFF1E222A)
        : const Color(0xFFF7F6FB);
    final fieldBorder = isDark ? Colors.white12 : const Color(0xFFE2E0E9);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: dialogBg,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 380),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Close button
            Align(
              alignment: Alignment.topRight,
              child: InkWell(
                onTap: () => Navigator.of(context).pop(),
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded,
                    color: isDark ? Colors.white60 : AppColors.primary,
                    size: 24,
                  ),
                ),
              ),
            ),

            // Center Icon
            Center(
              child: Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.primary.withOpacity(0.2)
                      : const Color(0xFFEDE9FE),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  widget.msg.isSlHit
                      ? Icons.shield_outlined
                      : (widget.msg.isGttHit
                            ? Icons.gps_fixed_rounded
                            : Icons.flag_rounded),
                  color: AppColors.primary,
                  size: 30,
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Title
            Text(
              widget.msg.isSlHit
                  ? 'Confirm SL Hit'
                  : (widget.msg.isGttHit
                        ? 'Confirm GTT Hit'
                        : 'Confirm Target Hit'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: titleColor,
              ),
            ),
            const SizedBox(height: 6),

            // Subtitle
            Text(
              widget.msg.isSlHit
                  ? 'SL hit on this price'
                  : (widget.msg.isGttHit
                        ? 'GTT hit on this price'
                        : 'Target hit on this price'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: bodyColor, height: 1.35),
            ),
            const SizedBox(height: 18),

            // Price Field
            TextField(
              controller: _priceController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                hintText: 'Enter price',
                hintStyle: TextStyle(
                  color: isDark ? Colors.white38 : const Color(0xFFB0B0B8),
                  fontSize: 15,
                ),
                filled: true,
                fillColor: fieldFill,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: fieldBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: fieldBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: AppColors.primary,
                    width: 1.5,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: fieldBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          color: titleColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: _onConfirm,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Confirm',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Fade-in open animation for chat dialogs (GTT, trail SL, trade details).
/// Every chat dialog goes through here, so they all share one motion.
///
/// Kept as a named helper rather than inlining [showAppDialog] at each call
/// site: there are a dozen of them and they must not drift apart.
Future<T?> showChatFadeDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showAppDialog<T>(
    context: context,
    builder: builder,
    barrierDismissible: barrierDismissible,
  );
}

/// Typing indicator shown once while a burst of unread messages is pending.
///
/// Stateless on purpose: the reveal timer belongs to the screen, so a burst of
/// any size shows exactly one of these.
class _UnreadRevealIndicator extends StatelessWidget {
  const _UnreadRevealIndicator();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Row(children: [SizedBox(width: 44), _TypingDots()]),
    );
  }
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1E222A) : Colors.white;
    final dotColor = isDark ? Colors.white60 : const Color(0xFF9E9E9E);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        double opacityFor(int i) {
          final phase = ((_controller.value * 3) - i).clamp(0.0, 1.0);
          return 0.25 + (phase * 0.75);
        }

        Widget dot(int i) => Opacity(
          opacity: opacityFor(i),
          child: Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
        );

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              dot(0),
              const SizedBox(width: 4),
              dot(1),
              const SizedBox(width: 4),
              dot(2),
            ],
          ),
        );
      },
    );
  }
}

/// Large “X” over invalidated trade cards (delete / recommendation void).
class _InvalidTradeCrossPainter extends CustomPainter {
  const _InvalidTradeCrossPainter({this.isDark = false});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = (isDark ? Colors.white54 : Colors.grey.shade500).withOpacity(
        0.65,
      )
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const inset = 8.0;
    canvas.drawLine(
      Offset(inset, inset),
      Offset(size.width - inset, size.height - inset),
      paint,
    );
    canvas.drawLine(
      Offset(size.width - inset, inset),
      Offset(inset, size.height - inset),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _InvalidTradeCrossPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

class _DottedLinePainter extends CustomPainter {
  const _DottedLinePainter({
    this.color,
    this.strokeWidth = 2,
    this.dashWidth = 6,
    this.gap = 4,
    this.isDark = false,
  });

  final Color? color;
  final double strokeWidth;
  final double dashWidth;
  final double gap;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color ?? (isDark ? Colors.white24 : Colors.grey.shade400)
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(x + dashWidth, size.height / 2),
        paint,
      );
      x += dashWidth + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DottedLinePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.dashWidth != dashWidth ||
      oldDelegate.gap != gap ||
      oldDelegate.isDark != isDark;
}

class _BlinkingCurrentPriceBadge extends StatefulWidget {
  const _BlinkingCurrentPriceBadge({
    required this.price,
    required this.isFetching,
    this.timeLabel = '',
    this.isRefreshing = false,
    this.onRefresh,
  });

  final String price;
  final bool isFetching;

  /// Clock time the price was fetched at. Hidden when empty.
  final String timeLabel;

  /// A fetch is in flight. Only swaps the refresh icon for a spinner; the
  /// price itself keeps showing so a background refresh is invisible.
  final bool isRefreshing;

  /// Null hides the refresh control (no price yet, or no trade id).
  final VoidCallback? onRefresh;

  @override
  State<_BlinkingCurrentPriceBadge> createState() =>
      _BlinkingCurrentPriceBadgeState();
}

class _BlinkingCurrentPriceBadgeState extends State<_BlinkingCurrentPriceBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
      lowerBound: 0.35,
      upperBound: 1.0,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Refresh control, or the in-flight spinner in its place.
  ///
  /// Sits outside the blink so it stays readable and tappable, and so a
  /// refresh never changes how the price itself is displayed.
  Widget _refreshControl() {
    if (widget.isRefreshing) {
      return Padding(
        padding: const EdgeInsets.all(7),
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(Colors.red.shade400),
          ),
        ),
      );
    }
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onRefresh,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(
            Icons.refresh_rounded,
            size: 18,
            color: Colors.red.shade600,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showRefreshControl = widget.isRefreshing || widget.onRefresh != null;

    // Kept identical in both themes (matches screenshots — red badge sits on
    // the always-white trade card, so it doesn't need a dark variant).
    return Container(
      padding: const EdgeInsets.only(left: 14, right: 8, top: 8, bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: FadeTransition(
              opacity: _controller,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.timeLabel.isEmpty
                        ? 'Current Market Price'
                        : 'Current Market Price · ${widget.timeLabel}',
                    style: TextStyle(
                      color: Colors.red.shade400,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.isFetching ? 'Getting live price' : widget.price,
                    style: TextStyle(
                      color: Colors.red.shade600,
                      fontSize: widget.isFetching ? 13 : 20,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (showRefreshControl) ...[
            const SizedBox(width: 6),
            _refreshControl(),
          ],
        ],
      ),
    );
  }
}

abstract class _ChatFeedItem {
  const _ChatFeedItem();
}

class _ChatFeedDateHeader extends _ChatFeedItem {
  const _ChatFeedDateHeader({required this.label});
  final String label;
}

class _ChatFeedNewMessages extends _ChatFeedItem {
  const _ChatFeedNewMessages();
}

class _ChatFeedMessage extends _ChatFeedItem {
  const _ChatFeedMessage({required this.index, required this.message});
  final int index;
  final ChatMessage message;
}

/// Scrolls itself into view once, on the first frame after it mounts.
///
/// Used instead of a GlobalKey + `Scrollable.ensureVisible` so nothing holds a
/// reference to a row that the ListView may recycle. The context used here is
/// this widget's own, so it is guaranteed to be mounted at the moment of the
/// call.
class _ScrollIntoViewOnce extends StatefulWidget {
  const _ScrollIntoViewOnce({
    required this.enabled,
    required this.onDone,
    required this.child,
  });

  /// Only scrolls while true. The wrapper stays mounted either way so that
  /// clearing the flag does not change the tree shape under this row.
  final bool enabled;
  final VoidCallback onDone;
  final Widget child;

  @override
  State<_ScrollIntoViewOnce> createState() => _ScrollIntoViewOnceState();
}

class _ScrollIntoViewOnceState extends State<_ScrollIntoViewOnce> {
  bool _done = false;

  @override
  void initState() {
    super.initState();
    if (widget.enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollIntoView());
    }
  }

  @override
  void didUpdateWidget(covariant _ScrollIntoViewOnce oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !oldWidget.enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollIntoView());
    }
  }

  void _scrollIntoView() {
    if (_done || !mounted || !widget.enabled) return;
    _done = true;
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable != null) {
      Scrollable.ensureVisible(
        context,
        // The feed is reversed, so its leading edge is the bottom of the
        // screen. Aligning the row's *trailing* edge is what puts it at the
        // top of the viewport, which is where a new message is wanted.
        alignment: 1.0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
