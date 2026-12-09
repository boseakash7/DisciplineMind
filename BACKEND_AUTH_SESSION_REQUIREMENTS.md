# Backend — Auth, Session & Forced Logout

**Audience:** backend engineers working on the DisciplineMind / Zeno AI API.

This document describes **exactly how the mobile app does login, logout and
auto-login today**, what the backend currently receives, and **what the backend
needs in order to log a user out remotely** (admin action, session expiry,
single-device enforcement, account suspension).

Sections 1–4 are *current behaviour* (describing the app as it ships today).
Sections 5–9 are *the requested contract* — what we need built, plus the app-side
changes that go with each piece.

---

## 0. TL;DR for the impatient

| Question | Answer today |
| --- | --- |
| What identifies a logged-in user on an API call? | A plain `user_id` form field in the request body. |
| Is there a token / JWT? | **No.** |
| Is there a session cookie? | Yes, a `session=` cookie, but it is **opportunistic** — the app stores it if the server sends it and replays it on form posts. Nothing breaks if the server ignores it. |
| Does the session expire? | **Never**, client side. The stored session lives in local storage until the user taps Logout or clears app data. |
| Does the app ask the server "is my session still valid?" on launch? | **No.** Auto-login is 100% offline. |
| Can the backend force a logout today? | **No.** There is no mechanism the app listens to. |
| What does the backend have to work with? | `user_id`, `device_id`, and an FCM token per device (sent to `fcm/sync`). |

**The single most important point:** because every endpoint authorizes on a
`user_id` in the request body, "revoking a session" server-side does not
currently stop anything. Forced logout needs **both** a backend mechanism
(sections 5–7) **and** an app-side change to honour it (section 8). Neither half
works alone.

---

## 1. Base URLs and the two API generations

Defined in `lib/services/api/api_config.dart`.

```
Live     https://api.disciplinedminds.in/api/          (currently commented out)
Staging  https://staging-api.disciplinedminds.in/api/  (ACTIVE in the current build)
```

On top of the base URL there are two routes:

- `"<base>v2test/"` — used **only** by this hard-coded allowlist:
  - `user/send-otp`
  - `user/verify-otp`
  - `user/register`
  - `user/login`
  - `process/setup`, `process/fetch`, `process/edit`, `process/update-broking-app`
  - `user/mind-control-active`
- `"<base>"` — everything else.

### ⚠️ Mismatch to be aware of

`user/logout` is **not** in the v2 allowlist. So:

| Call | Actual URL hit |
| --- | --- |
| Login / OTP / register | `…/api/v2test/user/verify-otp` |
| **Logout** | `…/api/user/logout` ← **no `v2test/`** |

If session state lives only in the `v2test` code path, the logout call is landing
in a different handler than the login call. Please confirm `…/api/user/logout`
exists and operates on the same session/user store. If logout must move under
`v2test/`, tell us and we will add it to the allowlist — a one-line app change.

---

## 2. Response envelope the app expects

Every endpoint must return this shape (`lib/services/api/api_services.dart`,
`_processResponse`):

**Success**

```json
{ "status": "ok", "payload": { ... } }
```

**Failure**

```json
{ "status": "error", "payload": "Human readable message shown to the user" }
```

Rules the app currently applies, in order:

1. If the body does not start with `{` or `[`, the app **strips everything up to
   the first `{`**. This exists purely to survive PHP notices / stray `<br />`
   before the JSON. Please don't rely on it.
2. `status == "ok"` → success. The whole decoded map becomes `response.data`.
3. Otherwise, if a `payload` key exists and is a non-empty string that is not
   HTML and does not contain `Exception:` → that string is shown to the user
   verbatim as the error message.
4. Otherwise → generic `"Something went wrong. Please try again."`

### ⚠️ The HTTP status code is ignored

As long as the body parses and contains `status: "ok"`, the app treats the call
as a success **even on HTTP 401/403/500**. HTTP codes are only consulted when
JSON parsing fails outright (then 5xx → "Server error", 404 → "Service
unavailable").

**Consequence:** returning a bare HTTP 401 to force a logout **will not work
today.** It parses as a generic error, the user sees a toast, and the session
stays on the device. See section 8.1 for the fix.

---

## 3. Login — the real flows

There is one live flow (phone + OTP) and one legacy flow (email/password) that
is no longer reachable from the UI.

### 3.1 Flow A — new/returning user via OTP

Code: `lib/ui/auth/phone_login_screen.dart`, `lib/ui/auth/otp_verify_screen.dart`,
`lib/controller/auth_controller.dart`.

```
PhoneLoginScreen
   │  user types phone
   ├─► POST user/send-otp        (x-www-form-urlencoded)  phone=<digits>
   │        payload: { phone, is_old_user, message }
   │
   ▼
OtpVerifyScreen   (4-digit OTP, 30s resend timer, SMS User Consent autofill)
   │  auto-submits as soon as 4 digits are present
   ├─► POST user/verify-otp      (x-www-form-urlencoded)  phone=<digits>&otp=<4 digits>
   │        payload: { is_old_user, user: { … } }
   │
   ├── is_old_user == true  ──►  applyLoggedInUser(user)  ──► MainHome (Chat tab)
   └── is_old_user == false ──►  SignUpScreen (phone locked)
                                   └─► POST user/register ──► applyLoggedInUser ──► MainHome
```

#### `POST user/send-otp`

Content type: `application/x-www-form-urlencoded`

| Field | Notes |
| --- | --- |
| `phone` | All whitespace stripped by the app (`"03 12 …"` → `"0312…"`). No country-code normalisation is done. |

Response:

```json
{
  "status": "ok",
  "payload": {
    "phone": "9876543210",
    "is_old_user": 1,
    "message": "OTP sent successfully"
  }
}
```

`is_old_user` is parsed leniently — `true`, `1`, `"1"`, `"true"` all mean
existing user. `payload.message` is shown to the user as a toast, so write it for
end users.

#### `POST user/verify-otp`

| Field | Notes |
| --- | --- |
| `phone` | whitespace-stripped |
| `otp` | exactly 4 digits (`_otpLength = 4` in the app — if OTP length ever changes, the app must ship a change too) |

Response for an **existing** user:

```json
{
  "status": "ok",
  "payload": {
    "is_old_user": 1,
    "trading_setup_type": "zeno_ai_signals",
    "user": {
      "id": "1234",
      "full_name": "…",
      "phone": "…",
      "email": "…",
      "created_at": "…",
      "trading_setup_type": "zeno_ai_signals",
      "dmt_level_id": 3,
      "dmt_level_code": "L3",
      "is_mind_controll_active": 1
    }
  }
}
```

Notes on the user object (`lib/model/login_reponse_model.dart`):

- `id` is **required**. If it is missing or empty the app aborts with
  "Something went wrong" and does not log in.
- Every scalar is read via `.toString()`, so `"1234"` and `1234` both work.
- `trading_setup_type` is read from `payload.user`, and if present at the
  `payload` root it **overrides** the one inside `user`.
- `is_mind_controll_active` accepts bool / `0`,`1` / `"true"`,`"false"`. (Note
  the double-l spelling — it is baked into the app, please keep it.)
- `dmt_level_id` must be an integer or an integer-parseable string.

Response for a **new** user: `is_old_user: 0`. `user` may be omitted; the app
routes to the sign-up screen.

#### `POST user/register`

| Field | Required | Notes |
| --- | --- | --- |
| `fullname` | yes | |
| `email` | yes | |
| `phone` | yes | whitespace-stripped |
| `password` | no | **Only sent when non-empty.** The OTP flow does not collect one, so in practice this field is usually absent. |

Must return the **same envelope as login** — `{ "status": "ok", "payload": { id, full_name, … } }`
— because the app logs the user straight in from the register response. If `payload.id`
is missing, the app shows "Account created, but login failed. Please login." and
sends the user back to the login screen.

### 3.2 Flow B — legacy email/password (`user/login`)

`ApiUrl.loginUrl = "user/login"` still exists and is still on the v2 allowlist,
but **no screen calls it.** Treat it as dormant. Don't remove it server-side
without telling us; don't build new behaviour on it either.

### 3.3 What "logged in" means on the device

`AuthController.applyLoggedInUser()` (`lib/controller/auth_controller.dart:55`)
does the following, in order:

1. Requires `payload.id`; aborts if absent.
2. `Common.userData.value = model` — the in-memory session.
3. `LocalStorageService.saveUserSession(model)` → writes the whole JSON to
   GetStorage under key **`user_session_json`**. *This is the thing that makes
   auto-login work.*
4. `GetStorage().write('user_id', id)` — a flat copy of the id, read by many
   services.
5. `NativeAppBlockService.saveUserIdForOverlay(id)` — pushes the id into native
   Android so the block overlay knows who it belongs to.
6. `checkAndStartTradingBlockIfPermitted()` — calls `process/fetch` and may start
   the app-blocking foreground service.
7. Resets and reloads the chat controller.
8. **FCM sync** (see below).
9. Navigates to `MainHomeScreen(initialIndex: 2)` (Chat tab).

#### FCM sync on every login and auto-login

```
POST fcm/sync          (multipart/form-data)
  user_id   = <id>
  device_id = <16-char random string, generated once per install>
  token     = <Firebase token>
```

Then the device subscribes to FCM **topics** `trade_alerts` and `dmt_score`.

`device_id` (`lib/common/device_utils.dart`) is a random 16-char string created
on first launch and persisted in local storage. It is **not** a hardware id: it
survives app updates but is regenerated on reinstall or "clear data". It is
stable enough for per-device session tracking, which matters for section 7.

**This is the only per-device registration the backend gets, and it is the
transport for push-based forced logout.** It must be stored per
`(user_id, device_id)` with the token upserted — see section 6.

---

## 4. Logout and auto-login today

### 4.1 Logout

Two near-identical implementations exist — `Common.logout()`
(`lib/common/common.dart:67`, used by the More screen and the alerts screen) and
`AuthController.logout()` (`lib/controller/auth_controller.dart:231`). Both do:

```
1. POST user/logout   (x-www-form-urlencoded)  user_id=<id>     ← best-effort
2. unsubscribe from FCM topics trade_alerts / dmt_score   (Common.logout only)
3. tear down GetX controllers, clear chat + alert state
4. remove local keys: user_session_json, email, password, user_id
5. remove the persisted session cookie (dm_session_cookie)
6. stop the native app-blocking service
7. navigate to PhoneLoginScreen
```

#### `POST user/logout`

| Field | Notes |
| --- | --- |
| `user_id` | the only field sent today |

Requirements on the backend side:

- **Must be idempotent.** It can arrive twice, or for a user who has no live
  session.
- **Must never be required to succeed.** Steps 2–7 run regardless of the
  response. If the server is down, the user is still logged out locally and the
  backend will never hear about it. Do not build logic that assumes this call
  always arrives.
- **Known gap:** it sends *no* `device_id` and no session identifier, so the
  backend cannot tell *which* device logged out. It can only nuke all sessions
  for that user. See section 8.3 — we will add `device_id`.

### 4.2 Auto-login — and why forced logout does not work today

`SplashScreen` → 2.5 s delay → `AuthController.autoLogin()`
(`lib/controller/auth_controller.dart:145`):

```
read user_session_json from local storage
   │
   ├── exists && payload.id != null ──► restore in-memory session
   │                                    write user_id
   │                                    start native block service
   │                                    POST fcm/sync   ← the ONLY network call
   │                                    ──► MainHome (Chat tab)
   │
   └── missing / malformed ──────────► PhoneLoginScreen
```

**There is no server round-trip that can reject the session.** `fcm/sync` is
fire-and-forget inside a `try { } catch (_) { }`; the app navigates to the home
screen whether it succeeds, fails, returns an error, or times out. There is no
expiry timestamp in the stored session, so a device stays "logged in" forever.

That is the gap this document exists to close.

### 4.3 The `session=` cookie — current, partial behaviour

`lib/services/api/api_services.dart`:

- After certain responses, the app regexes `Set-Cookie` for `session=([^;,\s]+)`
  and stores the value under `dm_session_cookie`.
- On later requests it sends `Cookie: session=<value>`.

Coverage is **inconsistent** and you need to know this before designing around it:

| Helper | Sends the cookie | Stores a new cookie from the response |
| --- | --- | --- |
| `postFormData` (form-urlencoded) | ✅ | ✅ |
| `postMultipartForm` | ✅ | ✅ |
| `postMultipartFile` | ✅ | ✅ |
| `postMessagesForm` | ✅ | ❌ |
| `get` | ❌ | ❌ |
| `postJson` | ❌ | ❌ |
| `patch` | ❌ | ❌ |

So: all JSON endpoints (coins, analysts, trading-apps, `llm/ask`, …) are
**completely unauthenticated except for the `user_id` in the body**, and never
see the cookie. Only `Max-Age` / `Expires` / `HttpOnly` attributes are discarded
— the app keeps the raw value until logout.

**Do not make cookie-based session enforcement the only gate on any endpoint
until section 8.2 ships.** It will break every GET/JSON call in the app.

---

## 5. What we need: forced logout

### 5.1 Triggers to support

| # | Trigger | Who fires it | Urgency |
| --- | --- | --- | --- |
| T1 | Admin revokes a device / all devices | Admin panel | Immediate |
| T2 | Account disabled / suspended / deleted | Admin or automation | Immediate |
| T3 | Session idle or absolute expiry | Cron / on-request check | Next app launch is fine |
| T4 | Login on a new device, single-device policy | `verify-otp` handler | Immediate on the old device |
| T5 | Subscription / entitlement lapsed, if it should force re-auth | Billing | Next launch |
| T6 | Phone number reassigned to a different account | Admin | Immediate |

### 5.2 The three mechanisms, and why all three

| Mechanism | Covers | Latency | Works when app is closed |
| --- | --- | --- | --- |
| **M1 — Rejection envelope on any API call** | T1–T6 | Next API call | n/a (takes effect on next use) |
| **M2 — Session check on launch & resume** | T1–T6 | Next launch / foreground | ✅ the reliable backstop |
| **M3 — FCM data push `force_logout`** | T1, T2, T4, T6 | Seconds | ❌ best-effort only |

M2 is the one that must be correct — M1 and M3 are how a logout becomes *fast*.
**M3 must never be the only path**, since push can be throttled by Android dozing,
revoked notification permission, or a stale token.

---

## 6. M1 + M2 — the contract we need

### 6.1 The rejection envelope (M1)

Any endpoint, when the caller's session is no longer valid, returns:

```http
HTTP/1.1 401 Unauthorized
Content-Type: application/json
```

```json
{
  "status": "unauthorized",
  "payload": {
    "code": "SESSION_REVOKED",
    "message": "You were signed out. Please log in again.",
    "force_logout": true
  }
}
```

Required properties:

- `status` is the literal string **`"unauthorized"`** — a value distinct from
  both `"ok"` and `"error"`, so the app can tell "log this user out" apart from
  "show an error toast".
- `payload.force_logout: true` is the explicit, unambiguous instruction. The app
  keys off this.
- `payload.code` — machine-readable, from the table below.
- `payload.message` — user-facing; it is shown verbatim on the login screen.
- Send HTTP 401 as well, for correctness and for logs. The app will key off the
  body (see section 2), but please don't send 200.

#### `code` values

| `code` | Trigger | Suggested message |
| --- | --- | --- |
| `SESSION_EXPIRED` | T3 | "Your session expired. Please log in again." |
| `SESSION_REVOKED` | T1 | "You were signed out. Please log in again." |
| `LOGGED_IN_ELSEWHERE` | T4 | "You logged in on another device." |
| `ACCOUNT_DISABLED` | T2 | "Your account has been disabled. Contact support." |
| `ACCOUNT_DELETED` | T2 | "This account no longer exists." |
| `USER_NOT_FOUND` | T6 / stale `user_id` | "Please log in again." |

Treat this list as closed-for-now but extensible: the app will force a logout on
**any** unrecognised code as long as `force_logout: true` is present, and show
`message` if provided.

#### Critical: do **not** return this envelope for

- Expired / wrong **OTP** — that is a normal `status: "error"`.
- Validation failures, missing params, rate limits.
- Anything on `user/send-otp`, `user/verify-otp`, `user/register` — the caller is
  not logged in yet, and returning `force_logout` mid-login would wipe a session
  that's in the middle of being created.
- Any server-side fault (5xx, DB down, timeout). **Never force a logout because
  of a backend failure** — it would mass-log-out the user base during an
  incident. Only return it when the session has been positively determined
  invalid.

### 6.2 Session validation endpoint (M2)

New endpoint. The app will call this on splash (before auto-login completes) and
on app resume.

```
POST user/session/validate      (application/x-www-form-urlencoded)
```

| Field | Required | Notes |
| --- | --- | --- |
| `user_id` | yes | from the stored session |
| `device_id` | yes | from `DeviceUtils.getDeviceId()` |
| `app_version` | optional | useful for forced-upgrade later |
| `platform` | optional | `android` / `ios` |

Also receives `Cookie: session=<…>` when one has been stored.

**Valid session:**

```json
{
  "status": "ok",
  "payload": {
    "session_valid": true,
    "user": {
      "id": "1234",
      "full_name": "…",
      "phone": "…",
      "email": "…",
      "created_at": "…",
      "trading_setup_type": "zeno_ai_signals",
      "dmt_level_id": 3,
      "dmt_level_code": "L3",
      "is_mind_controll_active": 1
    }
  }
}
```

Return the **full, current user object** — byte-identical in shape to the
`verify-otp` `payload.user`. The app will overwrite its stored session with it,
which gives you a free side benefit: server-side changes to
`trading_setup_type`, `dmt_level_id` or `is_mind_controll_active` propagate on
the next launch instead of being stuck at whatever was true at login.

**Invalid session:** the exact envelope from 6.1 (HTTP 401, `status:
"unauthorized"`, `force_logout: true`).

**Performance:** this sits on the splash screen's critical path, in front of
every app launch. Target **under 300 ms p95**, and keep it to a session/user
lookup — no heavy joins. The app will apply a short timeout (~5 s) and, on
timeout or network error, **proceed with the cached session** (fail-open). That
is deliberate: an offline user must still be able to open the app. It also means
**a revoked session can survive while a device is offline** — if a hard block is
required, it has to be enforced on the endpoints that actually serve data
(M1), not just here.

### 6.3 Server-side session state we need

Whatever the storage, the backend needs at minimum:

```
sessions
  id
  user_id
  device_id            -- from the app; may be NULL for legacy rows
  session_token        -- the value put in the `session` cookie
  platform             -- android | ios
  app_version
  created_at
  last_seen_at         -- bump on validate / any authenticated call
  expires_at           -- absolute expiry, nullable
  revoked_at           -- nullable
  revoked_reason       -- maps to the `code` values in 6.1
```

And on the user record: a status/flag (`active` / `disabled` / `deleted`) so T2
can be answered without touching every session row.

Session lifetime is your call, but please decide explicitly and tell us the
numbers, since they determine how often users see a login screen. A reasonable
default: **absolute expiry 90 days, idle expiry 30 days of no `last_seen_at`
bump.**

### 6.4 Admin / internal endpoints

Needed so support can actually use this. Shape is up to you; these are the
operations:

| Operation | Effect |
| --- | --- |
| Revoke one session (by `session_id` or `user_id` + `device_id`) | `revoked_at = now`, `revoked_reason = SESSION_REVOKED`; send M3 push to that device |
| Revoke all sessions for a user | same, every row; push to all the user's devices |
| Disable a user | user status → `disabled`; revoke all sessions with reason `ACCOUNT_DISABLED`; push to all devices |
| List a user's sessions | device_id, platform, created_at, last_seen_at, revoked_at — so support can see "3 devices, last seen …" |

These must be behind admin auth and must be audit-logged (who revoked, when,
why).

---

## 7. M3 — instant logout via FCM data push

For T1/T2/T4/T6 the user should be kicked within seconds, not on next launch.

### 7.1 Message shape

Send to the **device token** stored by `fcm/sync` for that `(user_id, device_id)`
— **not** to the `trade_alerts` / `dmt_score` topics. Topic sends would log out
every user on the platform.

```json
{
  "token": "<fcm token for that device>",
  "data": {
    "type": "force_logout",
    "code": "SESSION_REVOKED",
    "message": "You were signed out. Please log in again.",
    "user_id": "1234",
    "device_id": "aB3xK9…"
  },
  "android": { "priority": "high" },
  "apns": {
    "headers": { "apns-priority": "5", "apns-push-type": "background" },
    "payload": { "aps": { "content-available": 1 } }
  }
}
```

Requirements:

- **Data-only.** Do **not** include a `notification` block. Today, any foreground
  message on Android gets rendered as a visible notification
  (`NotificationHandler._handleForegroundMessage`) — a `notification` payload
  here would show the user a stray "Price Alerts" banner.
- `type` must be exactly `force_logout`, lowercase. The app's notification
  dispatcher already routes on `data['type']` (that is how `dmt_score` and
  `new_trade_opportunity` work), so this slots into the existing mechanism.
- Include `user_id` **and** `device_id`. The app will ignore the message if
  either does not match the locally stored session — this prevents a stale token
  on a re-used device from logging out the wrong account.
- FCM data payload values must be **strings**.
- iOS needs `content-available: 1` to be delivered as a background push.

### 7.2 Token hygiene — currently missing

`fcm/sync` is called on login **and on every auto-login**, so tokens stay fresh
while the app is in use. But:

- On logout, the app only unsubscribes from topics. The **device token stays
  registered server-side.** So a logged-out device keeps receiving pushes for its
  former user. Please **delete or deactivate the `(user_id, device_id)` token row
  in the `user/logout` handler**, and when a session is revoked.
- FCM will return `UNREGISTERED` / `INVALID_ARGUMENT` for dead tokens. Delete
  those rows when you see those errors, otherwise the table fills with
  uninstalled devices.
- The same physical device can map to several `user_id`s over time (user A logs
  out, user B logs in). Key on `(user_id, device_id)` and overwrite the token on
  each sync.

### 7.3 Push is not a guarantee

Dozing, Data Saver, revoked notification permission, force-stopped app, no
network — all silently drop the message. M3 reduces latency; **M1 and M2 are what
make the logout actually happen.** Never mark a session "logged out" purely
because a push was sent.

---

## 8. App-side work this requires

Listed so the split of responsibility is unambiguous. None of the backend work
above changes app behaviour until these ship.

### 8.1 Honour the rejection envelope *(required for M1)*

`_processResponse` in `lib/services/api/api_services.dart` currently only
recognises `status == "ok"` vs everything-else. It needs a third branch: when
`status == "unauthorized"` **or** `payload.force_logout == true`, call a central
`SessionGuard.forceLogout(code, message)` that:

- de-duplicates (one logout even if five calls fail at once),
- clears the local session exactly as `Common.logout()` does,
- skips the `user/logout` POST (the session is already dead server-side),
- navigates to `PhoneLoginScreen` and shows `message`.

It must **not** trigger on the OTP/register endpoints, and must **not** trigger
on parse failures or 5xx.

### 8.2 Make the cookie consistent *(prerequisite for cookie-based enforcement)*

`get`, `postJson` and `patch` need to attach `Cookie: session=…` and to persist
`Set-Cookie`, matching the form-post helpers. Until then, cookie enforcement can
only be applied to form-post endpoints. We should do this in the same release if
the backend plans to gate anything on the cookie.

### 8.3 Add `device_id` to logout *(so the backend can revoke one device)*

`Common.notifyBackendLogout()` will send `device_id` alongside `user_id`. The
backend should accept it as optional at first — revoke that specific session when
present, fall back to revoking all of the user's sessions when absent (older app
versions).

### 8.4 Call the validate endpoint *(required for M2)*

`AuthController.autoLogin()` gains a `user/session/validate` call between
"session found in storage" and "navigate to home", with a ~5 s timeout and
fail-open-on-network-error. Also fire it on app resume, throttled (e.g. at most
once every 60 s) so backgrounding the app doesn't hammer the endpoint.

The 2.5 s splash animation already in place means the validate call is usually
free in wall-clock terms — it can run in parallel with the animation.

### 8.5 Handle the `force_logout` push *(required for M3)*

`NotificationHandler` gains a `type == 'force_logout'` branch that verifies
`user_id` + `device_id` against the stored session, then calls the same
`SessionGuard.forceLogout`. This must be registered on the foreground, background
and terminated paths.

---

## 9. Rollout order

The two sides can ship independently if this order is respected.

| Phase | Backend | App | Safe to deploy alone? |
| --- | --- | --- | --- |
| 1 | Build `sessions` table, issue `session` cookie on verify-otp/register, bump `last_seen_at`. **Enforce nothing.** | — | ✅ Yes. Old clients ignore the cookie. |
| 2 | Add `user/session/validate`. Add admin revoke endpoints. Fix FCM token cleanup on logout. | — | ✅ Yes. Nothing calls validate yet. |
| 3 | — | Ship 8.1, 8.2, 8.3, 8.4, 8.5 | ✅ Yes. Validate returns `session_valid: true` for everyone, so nothing changes for users. |
| 4 | Start returning the 6.1 envelope for revoked/expired sessions. Start sending `force_logout` pushes. | — | ⚠️ **Only after phase 3 has meaningful adoption.** Before that, a 401 envelope just shows old clients an error toast and leaves them stuck in a broken session. |
| 5 | Turn on idle/absolute expiry. Optionally turn on single-device enforcement (T4). | — | ⚠️ Announce first — this logs real users out. |

### Before phase 4, please confirm back to us

1. Does `…/api/user/logout` (no `v2test/`) exist and hit the same session store as login? (section 1)
2. Chosen session lifetimes — absolute and idle. (section 6.3)
3. Is single-device enforcement (T4) wanted, or may a user stay logged in on several devices?
4. Will anything be gated on the `session` cookie, or will `user_id` remain the authorization key for now? This decides whether 8.2 is urgent. (section 4.3)
5. The final shape of the admin revoke endpoints, so support tooling can be wired up.

---

## Appendix A — endpoint quick reference

| Endpoint | Route | Method / content type | Fields | Sends cookie |
| --- | --- | --- | --- | --- |
| `user/send-otp` | `v2test/` | POST form-urlencoded | `phone` | ✅ |
| `user/verify-otp` | `v2test/` | POST form-urlencoded | `phone`, `otp` | ✅ |
| `user/register` | `v2test/` | POST form-urlencoded | `fullname`, `email`, `phone`, `password?` | ✅ |
| `user/login` *(dormant)* | `v2test/` | POST form-urlencoded | — | ✅ |
| `user/logout` | **base** | POST form-urlencoded | `user_id` (+ `device_id`, planned) | ✅ |
| `fcm/sync` | base | POST multipart | `user_id`, `device_id`, `token` | ✅ |
| `user/session/validate` **(new)** | TBD — please confirm | POST form-urlencoded | `user_id`, `device_id`, `app_version?`, `platform?` | ✅ |

## Appendix B — local keys the app stores

For debugging "why is this device still logged in" conversations.

| Key | Store | Contents | Cleared on logout |
| --- | --- | --- | --- |
| `user_session_json` | GetStorage | the full login response JSON — **this is what makes auto-login work** | ✅ |
| `user_id` | GetStorage | flat copy of the id | ✅ |
| `dm_session_cookie` | GetStorage | the `session` cookie value | ✅ |
| `device_id` | GetStorage | random 16-char per-install id | ❌ survives logout (intentional) |
| `email`, `password` | GetStorage | legacy email-login leftovers | ✅ |

Nothing is encrypted, and nothing carries an expiry timestamp. There is also a
native-side copy of `user_id` pushed to the Android block overlay
(`NativeAppBlockService.saveUserIdForOverlay`).

## Appendix C — relevant source files

| File | What's in it |
| --- | --- |
| `lib/controller/auth_controller.dart` | `sendOtp`, `verifyOtp`, `signUp`, `applyLoggedInUser`, `autoLogin`, `logout` |
| `lib/common/common.dart` | `notifyBackendLogout`, `Common.logout`, in-memory `userData` |
| `lib/services/api/api_services.dart` | request helpers, cookie persistence, `_processResponse` |
| `lib/services/api/api_config.dart` | base URLs, the `v2test` allowlist |
| `lib/services/api/api_url.dart` | every endpoint path |
| `lib/services/local_db.dart` | session persistence (`user_session_json`) |
| `lib/model/login_reponse_model.dart` | the user payload parser |
| `lib/model/otp_auth_models.dart` | send-otp / verify-otp parsers |
| `lib/common/device_utils.dart` | `device_id` generation |
| `lib/ui/splash_screen.dart` | the auto-login entry point |
| `lib/services/notification/notification_handler.dart` | FCM init, topics, `data['type']` routing |
