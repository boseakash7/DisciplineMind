import 'dart:convert';

/// Chat message types
enum ChatMessageType {
  simpleText,
  voiceMessage,
  aiWaiting, // Backend AI status bubble (`message_type: ai_msgs`)
  newTradeOpportunity,
  tradeExecutionPrompt,
  tradeExecuted,
  agentWithButton, // e.g. "Register for Demo" button
  alertHitWithButton, // GTT or upper/lower alert hit - shows text + button to unlock
  mctPlan, // Daily MCT plan message
  dmtScore, // Daily discipline analysis score card
  tradeSignal, // Process overview / Market signal card with quick actions
}

/// Base chat message
abstract class ChatMessage {
  final ChatMessageType type;
  final bool isFromUser;
  final String messageId;
  final bool isUnread;

  final bool sendFailed;

  /// Backend control key: show action buttons only when this is null.
  final dynamic actionTaken;

  /// Server timestamp (ISO-8601). Used for date separators and feed sorting.
  final String timestamp;

  const ChatMessage({
    required this.type,
    this.isFromUser = false,
    this.messageId = '',
    this.isUnread = false,
    this.sendFailed = false,
    this.actionTaken,
    this.timestamp = '',
  });
}

/// Simple text message
class SimpleTextMessage extends ChatMessage {
  final String text;
  final String tradeId;
  final bool animateResponse;
  final bool isGuardDeactivated;

  const SimpleTextMessage({
    required this.text,
    this.tradeId = '',
    this.animateResponse = false,
    this.isGuardDeactivated = false,
    super.isFromUser = false,
    super.messageId,
    super.isUnread,
    super.sendFailed,
    super.actionTaken,
    super.timestamp,
  }) : super(type: ChatMessageType.simpleText);
}

/// A locally-created outgoing voice note with local delivery state.
class VoiceMessage extends ChatMessage {
  final int durationSeconds;
  final String text;

  const VoiceMessage({
    required this.durationSeconds,
    this.text = 'Voice message',
    super.isFromUser = true,
    super.messageId,
    super.isUnread,
    super.sendFailed,
    super.actionTaken,
    super.timestamp,
  }) : super(type: ChatMessageType.voiceMessage);
}

/// Backend AI waiting / status bubble (`message_type: ai_msgs`).
class AiWaitingMessage extends ChatMessage {
  final String text;
  final String heading;
  final String tradeId;
  final String formattedSymbol;

  const AiWaitingMessage({
    required this.text,
    this.heading = '',
    this.tradeId = '',
    this.formattedSymbol = '',
    super.messageId,
    super.isUnread,
    super.actionTaken,
    super.timestamp,
  }) : super(type: ChatMessageType.aiWaiting);

  /// Presentation-only subtitle for the waiting bubble UI.
  String get subtitle {
    return heading;
  }
}

/// Agent message with a button (e.g. Register for Demo)
class AgentWithButtonMessage extends ChatMessage {
  final String text;
  final String buttonLabel;

  const AgentWithButtonMessage({
    required this.text,
    required this.buttonLabel,
    super.messageId,
    super.isUnread,
    super.actionTaken,
    super.timestamp,
  }) : super(type: ChatMessageType.agentWithButton);
}

/// New Trade Opportunity - card with trade details, clickable to open popup
class NewTradeOpportunityMessage extends ChatMessage {
  final String analystInfo; // e.g. "SEBI REG ANALYST - INH0000244567"
  final String instrument; // e.g. "SENSEX"
  final String contract; // e.g. "05 MAR 79000 PE"
  final String stopLoss; // e.g. "350"
  final String entryRange; // e.g. "390 - 400"
  final String frr; // e.g. "450"
  final String rtt; // optional
  final String frrRatio; // e.g. "1:1"
  final String rttRatio; // e.g. "Min 1:3"
  final List<int> lotNumbers; // e.g. [4, 4, 3, 1] for Stop, Entry, FRR, RTT
  final String action; // API trade action: "add", "delete", "update", etc.
  final String
  exchange; // e.g. "NSE", "CRYPTO" - concat with instrument for API
  final String tradeId; // ID of the trade
  /// Previous SL value from payload key `old_stop_loss_history` (edit flow).
  final String oldStopLoss;

  /// Previous Target value from payload key `old_take_profit_history` (edit flow).
  final String oldTakeProfit;

  /// Whether the GTT entry was edited (outer json `entry_changed`).
  ///
  /// Only the GTT edit flow sets it; a normal edit never changes the entry.
  final bool entryChanged;

  /// Whether the SL was edited (extracted from outer json)
  final bool slChanged;

  /// Whether the Target was edited (extracted from outer json)
  final bool tpChanged;

  /// Outer API `message` when [entity_type] is trade (e.g. instructions).
  final String apiMessage;

  /// Outer API `button_type` when [message_type] is button (e.g. open_app_button).
  final String buttonType;

  /// Preferred trade card title from payload `name`.
  final String tradeName;

  /// Preferred trade card subtitle from payload `symbol`.
  final String tradeSymbol;

  /// Broker-ready symbol to copy before opening the trading app.
  final String formattedSymbol;

  /// Optional user-specific live market price fetched by the backend.
  final String userLivePrice;

  /// Epoch/ISO timestamp for [userLivePrice].
  final String userLivePriceFetchedAt;

  /// Payload `direction`: `buy` or `sell`. Drives the signal badge.
  final String direction;

  /// True unless the payload explicitly says sell.
  bool get isSellSignal => direction.trim().toLowerCase() == 'sell';

  /// Short label for the signal badge, e.g. BUY / SELL.
  String get directionLabel =>
      direction.trim().isEmpty ? '' : direction.trim().toUpperCase();

  /// Outer API `is_watchlist_flow`.
  ///
  /// When true this trade shows the "add to watchlist" prompt instead of the
  /// normal execution prompt. The prompt is part of this same message, not a
  /// second bubble, so the card and its buttons share one timestamp and the
  /// buttons get the full bubble width.
  final bool isWatchlistFlow;

  /// Label for the watchlist button.
  final String watchlistButtonLabel;

  /// Live price when available, otherwise the original trade current price.
  String get currentMarketPrice =>
      userLivePrice.trim().isNotEmpty ? userLivePrice : rtt;

  bool get hasUserLivePrice => userLivePrice.trim().isNotEmpty;

  const NewTradeOpportunityMessage({
    required this.analystInfo,
    required this.instrument,
    required this.contract,
    required this.stopLoss,
    required this.entryRange,
    required this.frr,
    this.rtt = '',
    this.frrRatio = '1:1',
    this.rttRatio = 'Min 1:3',
    this.lotNumbers = const [4, 4, 3, 1],
    this.action = '',
    this.exchange = '',
    this.tradeId = '',
    this.oldStopLoss = '',
    this.oldTakeProfit = '',
    this.entryChanged = false,
    this.slChanged = false,
    this.tpChanged = false,
    this.apiMessage = '',
    this.buttonType = '',
    this.tradeName = '',
    this.tradeSymbol = '',
    this.formattedSymbol = '',
    this.userLivePrice = '',
    this.userLivePriceFetchedAt = '',
    this.direction = '',
    this.isWatchlistFlow = false,
    this.watchlistButtonLabel = 'ADD TO WATCHLIST',
    super.messageId,
    super.isUnread,
    super.actionTaken,
    super.timestamp,
  }) : super(type: ChatMessageType.newTradeOpportunity);

  /// Copies the message, changing only the named fields.
  ///
  /// Always prefer this over hand-building a new instance: every field is
  /// listed once here, so adding a field cannot be silently forgotten by a
  /// rebuild elsewhere. Dropping `isWatchlistFlow` this way is exactly how the
  /// ADD TO WATCHLIST button used to vanish after a live-price refresh.
  NewTradeOpportunityMessage copyWith({
    String? analystInfo,
    String? instrument,
    String? contract,
    String? stopLoss,
    String? entryRange,
    String? frr,
    String? rtt,
    String? frrRatio,
    String? rttRatio,
    List<int>? lotNumbers,
    String? action,
    String? exchange,
    String? tradeId,
    String? oldStopLoss,
    String? oldTakeProfit,
    bool? entryChanged,
    bool? slChanged,
    bool? tpChanged,
    String? apiMessage,
    String? buttonType,
    String? tradeName,
    String? tradeSymbol,
    String? formattedSymbol,
    String? userLivePrice,
    String? userLivePriceFetchedAt,
    String? direction,
    bool? isWatchlistFlow,
    String? watchlistButtonLabel,
    String? messageId,
    bool? isUnread,
    Object? actionTaken,
    bool clearActionTaken = false,
    String? timestamp,
  }) {
    return NewTradeOpportunityMessage(
      analystInfo: analystInfo ?? this.analystInfo,
      instrument: instrument ?? this.instrument,
      contract: contract ?? this.contract,
      stopLoss: stopLoss ?? this.stopLoss,
      entryRange: entryRange ?? this.entryRange,
      frr: frr ?? this.frr,
      rtt: rtt ?? this.rtt,
      frrRatio: frrRatio ?? this.frrRatio,
      rttRatio: rttRatio ?? this.rttRatio,
      lotNumbers: lotNumbers ?? this.lotNumbers,
      action: action ?? this.action,
      exchange: exchange ?? this.exchange,
      tradeId: tradeId ?? this.tradeId,
      oldStopLoss: oldStopLoss ?? this.oldStopLoss,
      oldTakeProfit: oldTakeProfit ?? this.oldTakeProfit,
      entryChanged: entryChanged ?? this.entryChanged,
      slChanged: slChanged ?? this.slChanged,
      tpChanged: tpChanged ?? this.tpChanged,
      apiMessage: apiMessage ?? this.apiMessage,
      buttonType: buttonType ?? this.buttonType,
      tradeName: tradeName ?? this.tradeName,
      tradeSymbol: tradeSymbol ?? this.tradeSymbol,
      formattedSymbol: formattedSymbol ?? this.formattedSymbol,
      userLivePrice: userLivePrice ?? this.userLivePrice,
      userLivePriceFetchedAt:
          userLivePriceFetchedAt ?? this.userLivePriceFetchedAt,
      direction: direction ?? this.direction,
      isWatchlistFlow: isWatchlistFlow ?? this.isWatchlistFlow,
      watchlistButtonLabel: watchlistButtonLabel ?? this.watchlistButtonLabel,
      messageId: messageId ?? this.messageId,
      isUnread: isUnread ?? this.isUnread,
      actionTaken: clearActionTaken ? null : (actionTaken ?? this.actionTaken),
      timestamp: timestamp ?? this.timestamp,
    );
  }

  NewTradeOpportunityMessage withLivePrice({
    required String price,
    required String fetchedAt,
  }) {
    return copyWith(userLivePrice: price, userLivePriceFetchedAt: fetchedAt);
  }
}

/// Trade Executed - unlocks trading apps, button is display-only
class TradeExecutedMessage extends ChatMessage {
  final String text;
  final String buttonLabel;

  const TradeExecutedMessage({
    this.text = 'Mind Control Guard is Deactivated.',
    this.buttonLabel = 'GTT / Levels Applied',
    super.messageId,
    super.isUnread,
    super.actionTaken,
    super.timestamp,
  }) : super(type: ChatMessageType.tradeExecuted);
}

/// Follow-up prompt shown as a separate message below a trade card.
class TradeExecutionPromptMessage extends ChatMessage {
  final String text;
  final NewTradeOpportunityMessage tradeData;

  const TradeExecutionPromptMessage({
    required this.tradeData,
    this.text = 'Mind Control Guard is Deactivated.',
    super.messageId,
    super.isUnread,
    super.actionTaken,
    super.timestamp,
  }) : super(type: ChatMessageType.tradeExecutionPrompt);
}

/// Daily DMT discipline score card (`message_type: dmt_score`).
class DmtScoreMessage extends ChatMessage {
  final String headline;
  final String scoreDate;
  final String instructionsScore;
  final String commitmentScore;
  final String acceptanceScore;
  final String patienceScore;
  final String consistencyScore;
  final String dmtTotalScore;
  final String dmtMaxScore;

  /// Optional API `bonus_score` (sum of consistency + patience).
  final String bonusScore;

  /// True when API payload included `acceptance_score`.
  final bool hasAcceptanceScore;

  /// True when API `acceptance_is_na` is set (show note instead of score bar).
  final bool acceptanceIsNa;

  /// API `acceptance_note` shown when [acceptanceIsNa] is true.
  final String acceptanceNote;

  /// Optional MCT analysis displayed above the DMT analysis button.
  final String mctAnalysisTitle;
  final String mctAnalysisBody;
  final List<DmtAnalysisSection> mctAnalysisSections;

  const DmtScoreMessage({
    this.headline = 'DMT Score',
    this.scoreDate = '',
    this.instructionsScore = '0',
    this.commitmentScore = '0',
    this.acceptanceScore = '0',
    this.patienceScore = '0',
    this.consistencyScore = '0',
    this.dmtTotalScore = '0',
    this.dmtMaxScore = '60',
    this.bonusScore = '0',
    this.hasAcceptanceScore = false,
    this.acceptanceIsNa = false,
    this.acceptanceNote = '',
    this.mctAnalysisTitle = '',
    this.mctAnalysisBody = '',
    this.mctAnalysisSections = const [],
    super.timestamp,
    super.messageId,
    super.isUnread,
    super.actionTaken,
  }) : super(type: ChatMessageType.dmtScore);
}

/// Daily MCT plan message (`message_type: mct_plan`).
class MctPlanMessage extends ChatMessage {
  final String heading;
  final String message;
  final String title;
  final String body;
  final List<DmtAnalysisSection> sections;

  const MctPlanMessage({
    this.heading = '',
    this.message = '',
    this.title = '',
    this.body = '',
    this.sections = const [],
    super.timestamp,
    super.messageId,
    super.isUnread,
    super.actionTaken,
  }) : super(type: ChatMessageType.mctPlan);
}

/// A heading/content pair from the optional DMT MCT analysis.
class DmtAnalysisSection {
  final String heading;
  final String content;

  const DmtAnalysisSection({this.heading = '', this.content = ''});
}

/// Trade Signal / Market Overview message with day range and quick actions
class TradeSignalMessage extends ChatMessage {
  final String headline;
  final String signalId;
  final String userId;
  final String processId;
  final String instrument;
  final String exchange;
  final String tradingsymbol;
  final String openPrice;
  final String currentPrice;
  final String dayLow;
  final String dayHigh;
  final String previousClose;
  final String gapPercent;
  final String changePercent;
  final String sequenceNo;
  final String status;
  final String createdAt;
  final String formattedSymbol;

  const TradeSignalMessage({
    required this.headline,
    this.signalId = '',
    this.userId = '',
    this.processId = '',
    this.instrument = '',
    this.exchange = '',
    this.tradingsymbol = '',
    this.openPrice = '',
    this.currentPrice = '',
    this.dayLow = '',
    this.dayHigh = '',
    this.previousClose = '',
    this.gapPercent = '',
    this.changePercent = '',
    this.sequenceNo = '',
    this.status = '',
    this.createdAt = '',
    this.formattedSymbol = '',
    super.timestamp,
    super.messageId,
    super.isUnread,
    super.actionTaken,
  }) : super(type: ChatMessageType.tradeSignal);
}

/// Alert hit (GTT or upper/lower) - text + button to acknowledge and unlock apps
class AlertHitWithButtonMessage extends ChatMessage {
  final String text;
  final String buttonLabel;
  final String buttonType;
  final String tradeId;
  final bool isGttHit;
  final bool isSlHit;
  final bool isTargetHit;
  final String status;
  final String targetHitPrice;
  final String hitAt;

  DateTime? get hitTime =>
      parseChatTimestamp(hitAt) ?? parseChatTimestamp(timestamp);

  final String formattedSymbol;
  final NewTradeOpportunityMessage? tradeData;

  /// Outer API `is_watchlist_flow`.
  ///
  /// When true a GTT hit shows a single "entry level is hit" button that
  /// submits the trade directly, with no parameters popup.
  final bool isWatchlistFlow;

  const AlertHitWithButtonMessage({
    required this.text,
    this.buttonLabel = 'Trade Executed',
    this.buttonType = '',
    this.tradeId = '',
    this.isGttHit = false,
    this.isSlHit = false,
    this.isTargetHit = false,
    this.status = '',
    this.targetHitPrice = '',
    this.hitAt = '',
    this.formattedSymbol = '',
    this.tradeData,
    this.isWatchlistFlow = false,
    super.messageId,
    super.isUnread,
    super.actionTaken,
    super.timestamp,
  }) : super(type: ChatMessageType.alertHitWithButton);

  /// Copies the alert, changing only the named fields. See the note on
  /// [NewTradeOpportunityMessage.copyWith].
  AlertHitWithButtonMessage copyWith({
    String? text,
    String? buttonLabel,
    String? buttonType,
    String? tradeId,
    bool? isGttHit,
    bool? isSlHit,
    bool? isTargetHit,
    String? status,
    String? targetHitPrice,
    String? hitAt,
    String? formattedSymbol,
    NewTradeOpportunityMessage? tradeData,
    bool? isWatchlistFlow,
    String? messageId,
    bool? isUnread,
    Object? actionTaken,
    bool clearActionTaken = false,
    String? timestamp,
  }) {
    return AlertHitWithButtonMessage(
      text: text ?? this.text,
      buttonLabel: buttonLabel ?? this.buttonLabel,
      buttonType: buttonType ?? this.buttonType,
      tradeId: tradeId ?? this.tradeId,
      isGttHit: isGttHit ?? this.isGttHit,
      isSlHit: isSlHit ?? this.isSlHit,
      isTargetHit: isTargetHit ?? this.isTargetHit,
      status: status ?? this.status,
      targetHitPrice: targetHitPrice ?? this.targetHitPrice,
      hitAt: hitAt ?? this.hitAt,
      formattedSymbol: formattedSymbol ?? this.formattedSymbol,
      tradeData: tradeData ?? this.tradeData,
      isWatchlistFlow: isWatchlistFlow ?? this.isWatchlistFlow,
      messageId: messageId ?? this.messageId,
      isUnread: isUnread ?? this.isUnread,
      actionTaken: clearActionTaken ? null : (actionTaken ?? this.actionTaken),
      timestamp: timestamp ?? this.timestamp,
    );
  }
}

String? _firstNonEmpty(Map<String, dynamic> p, List<String> keys) {
  for (final key in keys) {
    final v = p[key];
    if (v != null &&
        v.toString().trim().isNotEmpty &&
        v.toString().trim() != 'null') {
      return v.toString().trim();
    }
  }
  return null;
}

String _targetHitPriceFromPayload(
  Map<String, dynamic> p, {
  bool isSlHit = false,
  bool isGttHit = false,
  bool isWatchlistFlow = false,
}) {
  // Watchlist / BM reports the level the user set, not the tick that crossed
  // it: `gtt_price` for an entry hit, `lower_price` for a stop loss,
  // `upper_price` for a target. The two differ — a GTT set at 400 can report
  // `hit_price` 475.65 — and the watchlist screens name the configured
  // level. Every other flow keeps the traded price below.
  if (isWatchlistFlow) {
    final levelKey = isGttHit
        ? 'gtt_price'
        : (isSlHit ? 'lower_price' : 'upper_price');
    final level = _firstNonEmpty(p, [levelKey]);
    if (level != null) return level;
  }

  final hitPrice = _firstNonEmpty(p, ['hit_price', 'user_hit_price']);
  if (hitPrice != null) return hitPrice;

  final level = _firstNonEmpty(
    p,
    isSlHit
        ? const ['lower_price', 'stop_loss', 'price']
        : const ['upper_price', 'gtt_price', 'take_profit', 'price'],
  );
  if (level != null) return level;

  final trade = p['trade'];
  if (trade is Map) {
    final fromTrade = _firstNonEmpty(
      Map<String, dynamic>.from(trade),
      isSlHit
          ? const ['stop_loss', 'current_price', 'entry_price']
          : const ['take_profit', 'current_price', 'entry_price'],
    );
    if (fromTrade != null) return fromTrade;
  }
  return '';
}

/// Parse API message JSON into one or more chat messages.
/// Trade payloads can include both normal text + trade card, so we return a list.
List<ChatMessage> chatMessagesFromJson(Map<String, dynamic> json) {
  final messageType = (json['message_type'] ?? json['type'] ?? '').toString();
  final normalizedMessageType = messageType.trim().toLowerCase();
  final entityType = (json['entity_type'] ?? '').toString();
  final message = (json['message'] ?? '').toString();
  final messageId = (json['message_id'] ?? '').toString();
  final status = (json['message_status'] ?? '').toString().toLowerCase();
  final isUnread = status == 'unread';
  final buttonTypeOuter = (json['button_type'] ?? '').toString();
  final actionTaken = json['action_taken'];
  final outerTimestamp = (json['timestamp'] ?? '').toString();
  final entryChanged = _parseBoolFlag(json['entry_changed']);
  final slChanged = _parseBoolFlag(json['sl_changed']);
  final tpChanged = _parseBoolFlag(json['tp_changed']);

  /// Outer `is_watchlist_flow`. When true a normal trade message renders the
  /// watchlist prompt instead of the usual execution prompt. When false or
  /// absent, nothing about the trade flow changes.
  final isWatchlistFlow = _parseBoolFlag(json['is_watchlist_flow']);
  final payload = json['payload'];
  final payloadMap = payload is Map<String, dynamic>
      ? payload
      : (payload is Map ? Map<String, dynamic>.from(payload) : null);
  final payloadTradeMap = payloadMap?['trade'] is Map
      ? Map<String, dynamic>.from(payloadMap!['trade'] as Map)
      : null;
  final relatedTradeId =
      (payloadMap?['trade_id'] ??
              payloadMap?['id'] ??
              payloadTradeMap?['trade_id'] ??
              payloadTradeMap?['id'] ??
              payloadTradeMap?['trade_uid'] ??
              '')
          .toString();

  /// Trade map: [entity_type] is trade, or legacy [message_type] == trade.
  /// Button rows with [entity_type] trade (e.g. open_app_button) map here, not alert UI.
  final isTrade =
      payload != null &&
      payload is Map &&
      (entityType == 'trade' || messageType == 'trade');

  final isAlertButton = messageType == 'button' && entityType == 'alert';

  /// Persisted LLM text messages have explicit direction types. Parse the
  /// incoming response envelope so the chat never displays raw JSON.
  if (normalizedMessageType == 'outgoing_llm_text_msgs' ||
      normalizedMessageType == 'incoming_llm_text_msgs') {
    final isFromUser = normalizedMessageType == 'outgoing_llm_text_msgs';
    return [
      SimpleTextMessage(
        text: isFromUser ? message : _llmResponseText(message),
        isFromUser: isFromUser,
        tradeId: relatedTradeId,
        messageId: messageId,
        // The backend can return `unread` for the complete conversation
        // burst. Outgoing records must never trigger an unread UI state.
        isUnread: isFromUser ? false : isUnread,
        actionTaken: actionTaken,
        timestamp: outerTimestamp,
      ),
    ];
  }

  /// Persisted voice messages do not contain an audio file for playback in
  /// the chat history, but they should still use the voice-note bubble.
  if (normalizedMessageType == 'outgoing_llm_voice_msgs' ||
      normalizedMessageType == 'incoming_llm_voice_msgs') {
    return [
      VoiceMessage(
        durationSeconds: 0,
        text: _voiceMessageLabel(message),
        isFromUser: normalizedMessageType == 'outgoing_llm_voice_msgs',
        messageId: messageId,
        isUnread: normalizedMessageType == 'outgoing_llm_voice_msgs'
            ? false
            : isUnread,
        actionTaken: actionTaken,
        timestamp: outerTimestamp,
      ),
    ];
  }

  /// For `message_type: text`, always show plain text only.
  if (messageType.toLowerCase() == 'text') {
    return [
      SimpleTextMessage(
        text: message,
        tradeId: relatedTradeId,
        messageId: messageId,
        isUnread: isUnread,
        actionTaken: actionTaken,
        timestamp: outerTimestamp,
      ),
    ];
  }

  /// `fomo_delete` is a backend control row. It tells the client that the
  /// previously published trade represented by this row should disappear.
  if (normalizedMessageType == 'fomo_delete') {
    return [
      SimpleTextMessage(
        text: message,
        tradeId: relatedTradeId,
        messageId: messageId,
        isUnread: isUnread,
        actionTaken: actionTaken,
        timestamp: outerTimestamp,
      ),
    ];
  }

  /// Backend AI waiting/status messages — animated thinking / status bubble.
  /// `message_type: ai_msgs` always wins; do not inspect `entity_type`.
  if (messageType.toLowerCase() == 'ai_msgs' ||
      messageType.toLowerCase() == 'ai_msg') {
    return [
      AiWaitingMessage(
        text: message,
        heading: (json['heading'] ?? '').toString().trim(),
        tradeId: relatedTradeId,
        formattedSymbol: (payloadMap?['formatted_symbol'] ?? '')
            .toString()
            .trim(),
        messageId: messageId,
        isUnread: isUnread,
        actionTaken: actionTaken,
        timestamp: outerTimestamp,
      ),
    ];
  }

  /// For `message_type: create_process` or standalone `button`
  if (messageType.toLowerCase() == 'create_process' ||
      (messageType.toLowerCase() == 'button' && !isAlertButton && !isTrade)) {
    return [
      AgentWithButtonMessage(
        text: '',
        buttonLabel: message.isNotEmpty ? message : 'CREATE MY MCT PROCESS',
        messageId: messageId,
        isUnread: isUnread,
        actionTaken: actionTaken,
        timestamp: outerTimestamp,
      ),
    ];
  }

  if (messageType == 'dmt_score' || entityType == 'dmt_score') {
    final p = payloadMap ?? <String, dynamic>{};
    final mctAnalysis = p['mct_analysis'] is Map
        ? Map<String, dynamic>.from(p['mct_analysis'] as Map)
        : <String, dynamic>{};
    final mctSections = <DmtAnalysisSection>[];
    final rawMctSections = mctAnalysis['sections'];
    if (rawMctSections is List) {
      for (final rawSection in rawMctSections) {
        if (rawSection is! Map) continue;
        final section = Map<String, dynamic>.from(rawSection);
        mctSections.add(
          DmtAnalysisSection(
            heading: (section['heading'] ?? '').toString().trim(),
            content: (section['content'] ?? '').toString().trim(),
          ),
        );
      }
    }
    final hasAcceptance = p.containsKey('acceptance_score');
    final acceptanceIsNa = p.containsKey('acceptance_is_na')
        ? _parseBoolFlag(p['acceptance_is_na'])
        : false;
    return [
      DmtScoreMessage(
        headline: message.isNotEmpty ? message : 'DMT Score',
        scoreDate: (p['score_date'] ?? '').toString(),
        instructionsScore:
            (p['instructions_score'] ?? p['process_score'] ?? '0').toString(),
        commitmentScore: (p['commitment_score'] ?? '0').toString(),
        acceptanceScore: (p['acceptance_score'] ?? '0').toString(),
        patienceScore: (p['patience_score'] ?? '0').toString(),
        consistencyScore: (p['consistency_score'] ?? '0').toString(),
        dmtTotalScore: (p['dmt_total_score'] ?? '0').toString(),
        dmtMaxScore: (p['dmt_max_score'] ?? '60').toString(),
        bonusScore: (p['bonus_score'] ?? '0').toString(),
        hasAcceptanceScore: hasAcceptance,
        acceptanceIsNa: acceptanceIsNa,
        acceptanceNote: (p['acceptance_note'] ?? '').toString().trim(),
        mctAnalysisTitle: (mctAnalysis['title'] ?? '').toString().trim(),
        mctAnalysisBody: (mctAnalysis['body'] ?? '').toString().trim(),
        mctAnalysisSections: mctSections,
        messageId: messageId,
        isUnread: isUnread,
        actionTaken: actionTaken,
        timestamp: outerTimestamp,
      ),
    ];
  }

  if (normalizedMessageType == 'mct_plan' ||
      entityType.trim().toLowerCase() == 'mct_plan') {
    final p = payloadMap ?? <String, dynamic>{};
    final sections = <DmtAnalysisSection>[];
    final rawSections = p['sections'];
    if (rawSections is List) {
      for (final rawSection in rawSections) {
        if (rawSection is! Map) continue;
        final section = Map<String, dynamic>.from(rawSection);
        sections.add(
          DmtAnalysisSection(
            heading: (section['heading'] ?? '').toString().trim(),
            content: (section['content'] ?? '').toString().trim(),
          ),
        );
      }
    }
    return [
      MctPlanMessage(
        heading: (json['heading'] ?? '').toString().trim(),
        message: message.trim(),
        title: (p['title'] ?? '').toString().trim(),
        body: (p['body'] ?? '').toString().trim(),
        sections: sections,
        messageId: messageId,
        isUnread: isUnread,
        actionTaken: actionTaken,
        timestamp: outerTimestamp,
      ),
    ];
  }

  if (messageType == 'trade_signal' || entityType == 'trade_signal') {
    final p = payloadMap ?? <String, dynamic>{};
    return [
      TradeSignalMessage(
        headline: message.isNotEmpty ? message : 'Market Overview',
        signalId: (p['id'] ?? '').toString(),
        userId: (p['user_id'] ?? '').toString(),
        processId: (p['v2test_trading_process_id'] ?? '').toString(),
        instrument: (p['instrument'] ?? 'Nifty 50').toString(),
        exchange: (p['exchange'] ?? 'NSE').toString(),
        tradingsymbol: (p['tradingsymbol'] ?? p['instrument'] ?? 'NIFTY 50')
            .toString(),
        openPrice: (p['open_price'] ?? '').toString(),
        currentPrice: (p['current_price'] ?? '').toString(),
        dayLow: (p['day_low'] ?? '').toString(),
        dayHigh: (p['day_high'] ?? '').toString(),
        previousClose: (p['previous_close'] ?? '').toString(),
        gapPercent: (p['gap_percent'] ?? '').toString(),
        changePercent: (p['change_percent'] ?? '').toString(),
        sequenceNo: (p['sequence_no'] ?? '').toString(),
        status: (p['status'] ?? '').toString(),
        createdAt: (p['created_at'] ?? '').toString(),
        formattedSymbol: (p['formatted_symbol'] ?? '').toString().trim(),
        timestamp: outerTimestamp,
        messageId: messageId,
        isUnread: isUnread,
        actionTaken: actionTaken,
      ),
    ];
  }

  if (isAlertButton) {
    final p = payload != null && payload is Map
        ? Map<String, dynamic>.from(payload)
        : <String, dynamic>{};
    final buttonType = (json['button_type'] ?? '').toString();
    final hitType = (p['hit_type'] ?? '').toString().toLowerCase().trim();
    final pStatus = (p['status'] ?? '').toString().toLowerCase().trim();
    final tradeMap = p['trade'] is Map
        ? Map<String, dynamic>.from(p['trade'] as Map)
        : null;
    final tradeStatus = (tradeMap?['status'] ?? '')
        .toString()
        .toLowerCase()
        .trim();
    final jsonStatus = (json['status'] ?? '').toString().toLowerCase().trim();
    final lowerMessage = message.toLowerCase();

    final isGttHit =
        p['gtt_price'] != null ||
        hitType == 'gtt' ||
        tradeStatus.contains('gtt') ||
        pStatus.contains('gtt') ||
        lowerMessage.contains('gtt hit') ||
        lowerMessage.contains('gtt is hit');

    final isSlHit =
        !isGttHit &&
        (hitType == 'lower' ||
            hitType.contains('sl') ||
            tradeStatus == 'hit_lower' ||
            tradeStatus.contains('lower') ||
            tradeStatus.contains('sl') ||
            pStatus == 'hit_lower' ||
            jsonStatus == 'hit_lower' ||
            lowerMessage.contains('sl is hit') ||
            lowerMessage.contains('sl hit') ||
            lowerMessage.contains('stop loss'));

    final isTargetHit =
        !isGttHit &&
        !isSlHit &&
        (hitType == 'upper' ||
            hitType.contains('target') ||
            tradeStatus == 'hit_upper' ||
            tradeStatus.contains('upper') ||
            tradeStatus.contains('target') ||
            pStatus == 'hit_upper' ||
            jsonStatus == 'hit_upper' ||
            lowerMessage.contains('target order') ||
            lowerMessage.contains('target hit') ||
            lowerMessage.contains('target is hit') ||
            buttonType == 'trade_executed');

    String buttonLabel;
    if (p['button_label'] != null &&
        p['button_label'].toString().trim().isNotEmpty) {
      buttonLabel = p['button_label'].toString().trim();
    } else if (isSlHit) {
      buttonLabel = 'Yes! SL is hit';
    } else if (isGttHit) {
      buttonLabel = 'Yes! GTT is hit';
    } else if (isTargetHit || buttonType == 'trade_executed') {
      buttonLabel = 'Yes! Target is hit';
    } else {
      buttonLabel = 'Trade Executed';
    }
    final tradeId = (p['trade_id'] ?? p['id'] ?? '').toString();

    NewTradeOpportunityMessage? tradeData;
    if (isGttHit && p['trade'] != null && p['trade'] is Map) {
      final tp = Map<String, dynamic>.from(p['trade']);
      final header = (tp['header'] ?? '').toString();
      final name = (tp['name'] ?? '').toString();
      final symbol = (tp['symbol'] ?? '').toString();
      final exchange = (tp['exchange'] ?? '').toString();
      final entryPrice = (tp['entry_price'] ?? '').toString();
      final stopLoss = (tp['stop_loss'] ?? '').toString();
      final takeProfit = (tp['take_profit'] ?? '').toString();
      final currentPrice = (tp['current_price'] ?? '').toString();
      final formattedSymbol =
          (tp['formatted_symbol'] ?? p['formatted_symbol'] ?? '').toString();
      final livePrice = _userLivePriceFromPayload(tp);
      final oldStopLoss = (tp['old_stop_loss_history'] ?? '').toString();
      final oldTakeProfit = (tp['old_take_profit_history'] ?? '').toString();
      final action = (tp['action'] ?? '').toString();
      final tradeId =
          (p['trade_id'] ?? tp['trade_id'] ?? tp['id'] ?? tp['trade_uid'] ?? '')
              .toString();
      final analystFromTrade = (tp['analyst_info'] ?? tp['analystInfo'] ?? '')
          .toString()
          .trim();

      tradeData = NewTradeOpportunityMessage(
        analystInfo: analystFromTrade.isNotEmpty
            ? analystFromTrade
            : (exchange.isNotEmpty
                  ? 'TRADE SIGNAL - $exchange'
                  : 'TRADE SIGNAL'),
        instrument: header,
        contract: symbol,
        stopLoss: stopLoss,
        entryRange: entryPrice,
        frr: takeProfit,
        rtt: currentPrice,
        lotNumbers: const [1, 1, 1, 1],
        action: action,
        exchange: exchange,
        tradeId: tradeId,
        oldStopLoss: oldStopLoss,
        oldTakeProfit: oldTakeProfit,
        entryChanged: entryChanged,
        slChanged: slChanged,
        tpChanged: tpChanged,
        apiMessage: message.trim(),
        buttonType: buttonTypeOuter,
        tradeName: name,
        tradeSymbol: symbol,
        formattedSymbol: formattedSymbol.trim(),
        userLivePrice: livePrice.price,
        userLivePriceFetchedAt: livePrice.fetchedAt,
        direction: (tp['direction'] ?? '').toString(),
        messageId: messageId,
        isUnread: isUnread,
        actionTaken: actionTaken,
        timestamp: outerTimestamp,
      );
    }

    return [
      AlertHitWithButtonMessage(
        text: message.isNotEmpty ? message : 'Your alert has been triggered.',
        buttonLabel: buttonLabel,
        buttonType: buttonType,
        tradeId: tradeId,
        isGttHit: isGttHit,
        isSlHit: isSlHit,
        isTargetHit: isTargetHit,
        status: status,
        hitAt: (p['hit_at'] ?? '').toString(),
        targetHitPrice: _targetHitPriceFromPayload(
          p,
          isSlHit: isSlHit,
          isGttHit: isGttHit,
          isWatchlistFlow: isWatchlistFlow,
        ),
        // A hit payload carries no `formatted_symbol` of its own — the
        // readable contract ("SENSEX 84300 10 DEC CE") only ever sits inside
        // the nested `trade`. Without this fallback every SL and target hit
        // reports an empty symbol, since `tradeData` is built for GTT hits
        // alone.
        formattedSymbol:
            (p['formatted_symbol'] ?? tradeMap?['formatted_symbol'] ?? '')
                .toString()
                .trim(),
        tradeData: tradeData,
        isWatchlistFlow: isWatchlistFlow,
        messageId: messageId,
        isUnread: isUnread,
        actionTaken: actionTaken,
        timestamp: outerTimestamp,
      ),
    ];
  }

  if (isTrade) {
    final p = Map<String, dynamic>.from(payload);
    final header = (p['header'] ?? '').toString();
    final symbol = (p['symbol'] ?? '').toString();
    final name = (p['name'] ?? '').toString();
    final contract = symbol.trim().isNotEmpty ? symbol : name;
    final exchange = (p['exchange'] ?? '').toString();
    final entryPrice = (p['entry_price'] ?? '').toString();
    final stopLoss = (p['stop_loss'] ?? '').toString();
    final takeProfit = (p['take_profit'] ?? '').toString();
    final currentPrice = (p['current_price'] ?? '').toString();
    final formattedSymbol = (p['formatted_symbol'] ?? '').toString();
    final livePrice = _userLivePriceFromPayload(p);
    final oldStopLoss = (p['old_stop_loss_history'] ?? '').toString();
    final oldTakeProfit = (p['old_take_profit_history'] ?? '').toString();
    final action = (p['action'] ?? '').toString();
    final tradeId = (p['trade_id'] ?? p['id'] ?? p['trade_uid'] ?? '')
        .toString();
    final analystFromPayload = (p['analyst_info'] ?? p['analystInfo'] ?? '')
        .toString()
        .trim();

    final apiMessage = message.trim();

    final parsed = <ChatMessage>[];
    final tradeMessage = NewTradeOpportunityMessage(
      analystInfo: analystFromPayload.isNotEmpty
          ? analystFromPayload
          : (exchange.isNotEmpty ? 'TRADE SIGNAL - $exchange' : 'TRADE SIGNAL'),
      instrument: header,
      contract: contract,
      stopLoss: stopLoss,
      entryRange: entryPrice,
      frr: takeProfit,
      rtt: currentPrice,
      lotNumbers: const [1, 1, 1, 1],
      action: action,
      exchange: exchange,
      tradeId: tradeId,
      oldStopLoss: oldStopLoss,
      oldTakeProfit: oldTakeProfit,
      entryChanged: entryChanged,
      slChanged: slChanged,
      tpChanged: tpChanged,
      apiMessage: apiMessage,
      buttonType: buttonTypeOuter,
      tradeName: name,
      tradeSymbol: symbol,
      formattedSymbol: formattedSymbol.trim(),
      userLivePrice: livePrice.price,
      userLivePriceFetchedAt: livePrice.fetchedAt,
      direction: (p['direction'] ?? '').toString(),
      isWatchlistFlow: isWatchlistFlow,
      messageId: messageId,
      isUnread: isUnread,
      actionTaken: actionTaken,
      timestamp: outerTimestamp,
    );
    parsed.add(tradeMessage);

    /// The watchlist prompt is rendered inside this same message, so no
    /// execution prompt is appended and no second bubble is created.
    if (isWatchlistFlow) return parsed;

    if (_isTradePromptAction(action)) {
      parsed.add(
        TradeExecutionPromptMessage(
          tradeData: tradeMessage,
          messageId: messageId,
          isUnread: isUnread,
          actionTaken: actionTaken,
          timestamp: outerTimestamp,
        ),
      );
    }
    return parsed;
  }

  return [
    SimpleTextMessage(
      text: message.isNotEmpty ? message : 'Unknown message',
      tradeId: relatedTradeId,
      messageId: messageId,
      isUnread: isUnread,
      actionTaken: actionTaken,
      timestamp: outerTimestamp,
    ),
  ];
}

({String price, String fetchedAt}) _userLivePriceFromPayload(
  Map<String, dynamic> payload,
) {
  final raw = payload['user_live_price_fetch'];
  if (raw is! Map) return (price: '', fetchedAt: '');
  final livePrice = raw['live_price'];
  final fetchedAt = raw['fetched_at'];
  return (
    price: livePrice == null ? '' : livePrice.toString(),
    fetchedAt: fetchedAt == null ? '' : fetchedAt.toString(),
  );
}

/// Formats an epoch/ISO timestamp as a compact relative age label.
String relativeTimeLabel(String raw, {DateTime? now}) {
  final timestamp = _parseFlexibleTimestamp(raw);
  if (timestamp == null) return '';

  final current = (now ?? DateTime.now()).toUtc();
  final age = current.difference(timestamp.toUtc());
  if (age.isNegative || age.inMinutes < 1) return 'just now';
  if (age.inHours < 1) return '${age.inMinutes} min ago';
  if (age.inDays < 1) return '${age.inHours} hr ago';
  if (age.inDays == 1) return 'yesterday';
  return '${age.inDays} days ago';
}

/// Parses an epoch-seconds, epoch-millis or ISO chat timestamp.
///
/// Public because the watchlist grace period is counted from the timestamp
/// the backend stamped on the request message.
DateTime? parseChatTimestamp(String raw) => _parseFlexibleTimestamp(raw);

DateTime? _parseFlexibleTimestamp(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return null;
  final numeric = int.tryParse(value);
  if (numeric != null) {
    final milliseconds = numeric.abs() > 100000000000
        ? numeric
        : numeric * 1000;
    return DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
  }
  return DateTime.tryParse(value);
}

bool _isTradePromptAction(String action) {
  final a = action.toLowerCase();
  // Edit flow has its own dedicated UI (edit_button), so avoid generic prompt.
  return a == 'add' || a == 'update';
}

bool _parseBoolFlag(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  final s = value?.toString().toLowerCase().trim() ?? '';
  return s == 'true' || s == '1' || s == 'yes';
}

String _llmResponseText(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return '';

  final candidates = <String>[
    value,
    // Some legacy responses contain markdown escapes such as \\* inside a
    // JSON string. They are not valid JSON escapes, so normalize them before
    // the fallback decode.
    value.replaceAll(r'\*', '*'),
  ];

  for (final candidate in candidates) {
    try {
      final decoded = jsonDecode(candidate);
      if (decoded is Map) {
        for (final key in const [
          'response_markdown',
          'response',
          'message',
          'text',
        ]) {
          final result = decoded[key];
          if (result != null && result.toString().trim().isNotEmpty) {
            return result.toString().trim();
          }
        }
      }
    } catch (_) {
      // Keep the original message when the backend sends plain text or
      // legacy JSON that cannot be decoded.
    }
  }
  return value;
}

String _voiceMessageLabel(String raw) {
  final value = raw.trim();
  if (value.isEmpty || value.toLowerCase().contains('voice message')) {
    return 'Voice message';
  }
  return value;
}

/// Backward-compatible helper when callers expect a single message.
ChatMessage chatMessageFromJson(Map<String, dynamic> json) {
  final parsed = chatMessagesFromJson(json);
  return parsed.first;
}
