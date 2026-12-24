class ApiUrl {
  /// Broker apps list for blocking / GTT behaviour (GET, JSON).
  static const String tradingApps = 'trading-apps';

  /// DMT levels for Trades tab dropdown (GET, JSON).
  static const String dmtLevels = 'dmt-levels';

  /// Hit trades for selected level (POST form: user_id, level_id).
  static const String dmtLevelUserHitTrades = 'dmt-level/user-hit-trades';

  /// DMT score history for Analysis tab (POST form: user_id).
  static const String dmtScoreHistory = 'dmt-score/history';

  /// User return percentages for Analysis tab (POST form: user_id, level_id).
  static const String dmtLevelUserReturnPercentages =
      'dmt-level/user-return-percentages';

  /// User levels summary for BM tab (POST form: user_id).
  static const String dmtLevelUserLevelsSummary =
      'dmt-level/user-levels-summary';

  static const String loginUrl = "user/login";
  static const String logoutUrl = "user/logout";

  /// Checks the locally stored session against the server (POST form:
  /// user_id, email, phone). Returns `payload.session_valid` or the
  /// `SESSION_INVALID` code when the user no longer exists.
  static const String sessionValidate = "user/session/validate";
  static const String sendOtpUrl = "user/send-otp";
  static const String verifyOtpUrl = "user/verify-otp";
  static const String searchInstrument = "instrument/search";
  static const String getAlertsByUser = "alert/get-by-user-id";

  /// API to check if trading apps should stay blocked. Returns { "should_block": true/false }.
  /// Backend can use alerts or any logic. If endpoint missing, app falls back to getAlertsByUser.
  static const String shouldBlockApps = "alert/should-block-apps";
  static const String deleteAlert = "alert/delete";
  static const String createAlertUrl = "alert/create";
  static const String signUpUrl = "user/register";
  static const String quoteUrl = "instrument/quote";

  static const String fcmSync = "fcm/sync";

  // ----------------------------------------------------------------- coins
  /// Public config incl. `razorpay_key_id` / `razorpay_mode` (GET, JSON).
  static const String configKeys = "config/keys";

  /// Active coin packages (GET, JSON).
  static const String coinPackages = "coin-packages";

  /// Coupon preview (POST JSON: user_id, package_id, coupon_code).
  static const String coinCouponsApply = "coin-coupons/apply";

  /// Create a Razorpay order (POST JSON: user_id, package_id, coupon_code?).
  static const String coinOrdersCreate = "coin-orders/create";

  /// Verify a Razorpay checkout success (POST JSON: user_id, razorpay_*).
  static const String coinOrdersVerify = "coin-orders/verify";

  /// Wallet balance + ledger (GET, JSON: ?user_id=).
  static const String coinsWallet = "coins/wallet";

  /// Coin order history (GET, JSON: ?user_id=).
  static const String coinOrdersHistory = "coin-orders/history";

  // --------------------------------------------------------------- analysts
  /// Active analysts (GET, JSON). With ?segment=, &instrument= and
  /// &option_trade_type= only those available for that selection.
  static const String analysts = "analysts";

  /// Analyst profile with its active packages (GET, JSON: ?analyst_id=).
  static const String analystDetails = "analyst/details";

  /// Direct subscription activation (POST JSON: user_id, analyst_id,
  /// package_id). No payment or token debit happens server side yet.
  static const String analystSubscribe = "analyst/subscribe";

  /// Razorpay order for one month, in the analyst's own account (POST JSON:
  /// user_id, analyst_id, package_id, mitc_accepted), and its confirmation
  /// (POST JSON: user_id and the three razorpay_* checkout values).
  static const String analystOrderCreate = "analyst/order/create";
  static const String analystOrderVerify = "analyst/order/verify";

  /// Digio link to sign the MITC with an Aadhaar OTP, or with check=true only
  /// whether it is signed (POST JSON: user_id, analyst_id, check).
  static const String analystMitcSign = "analyst/mitc/sign";

  /// Records that the MITC was accepted after paying (POST JSON: user_id,
  /// subscription_id).
  static const String analystMitcAccept = "analyst/mitc/accept";

  /// Subscription history, newest first (GET, JSON: ?user_id=). Each row
  /// carries `is_following`, the source of truth for the Follow button.
  static const String analystSubscriptions = "analyst/subscriptions";

  /// Resumes trade delivery for an analyst the user still subscribes to
  /// (POST JSON: user_id, analyst_id). Only signals sent after the call
  /// arrive; the ones missed while unfollowed are not replayed.
  static const String analystFollow = "analyst/follow";

  /// Stops this analyst's pending flow and future signals (POST JSON:
  /// user_id, analyst_id). The subscription itself stays active.
  static const String analystUnfollow = "analyst/unfollow";

  static const String getMessagesByUser = "messages/get-by-user";
  static const String gttAlertCreate = "gtt/alert/create";
  static const String tradeLivePrice = "trade/live-price";

  /// Confirms user deleted the trade in the broker app (form: trade_id, user_id).
  static const String deleteTrade = "delete/trade";

  /// Confirms user trailed the SL in the broker app (form: trade_id, user_id).
  static const String editTrade = "edit/trade";
  static const String editGtt = "edit/gtt";

  /// Confirms user updated the GTT in the broker app (form: trade_id, user_id, new_entry).
  // static const String editGtt = "edit/gtt";

  /// Confirms target hit (form: trade_id, user_id, hit_price).
  static const String tradeExecuted = "trade/executed";

  /// Confirms GTT was missed (form: user_id, trade_id).
  static const String gttMissed = "trade/gtt-missed";

  /// Set up trading process (form: user_id, trading_segment, instrument, trading_capital, trades_per_day, max_risk_percent, market_entry_time, broking_app, permission_overlay_enabled, permission_usage_stats_enabled, terms_accepted).
  static const String processSetup = "process/setup";

  /// Instruments offered for a segment, plus buying/selling for options
  /// (GET, JSON: ?segment=equity|options|futures).
  static const String processInstruments = "process/instruments";

  /// Fetch user process details (form: user_id).
  static const String processFetch = "process/fetch";

  /// Edit/update existing process (form: user_id, process_id, trading_segment, instrument, trading_capital, trades_per_day, max_risk_percent, market_entry_time, broking_app, permission_overlay_enabled, permission_usage_stats_enabled, terms_accepted).
  static const String processEdit = "process/edit";

  /// Update only the user's selected trading app (form: user_id, broking_app).
  static const String processUpdateBrokingApp = "process/update-broking-app";

  /// Endpoint to send user query to LLM AI (POST JSON: user_id, user_query).
  static const String llmAsk = "llm/ask";

  /// Endpoint to send a recorded voice note directly to the voice-chat API.
  static const String voiceChatAsk = 'voice-chat/ask';

  /// Activate Mind Control (POST form: user_id, is_mind_controll_active).
  static const String mindControlActive = "user/mind-control-active";

  /// Upload the local diagnostic log file (multipart field: log_file).
  static const String diagnosticUploadLog = 'diagnostic/upload-log';

  /// Fetches today's optional MCT plan (POST form: user_id).
  static const String notificationToday = 'notification/today';
}
