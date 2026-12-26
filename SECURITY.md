# Security and privacy

NotchPing reads your notifications, which can contain private messages and verification codes. This page
explains exactly what it touches, so you can decide what to grant.

## What NotchPing reads

| Source | Permission | What is read |
|---|---|---|
| Native banners | Accessibility | The banner's text and button names, while it is on screen |
| Notification Center database (`~/Library/Group Containers/group.com.apple.usernoted/db2/db`) | Full Disk Access | New records (title, subtitle, body, app). Read-only |
| Microphone / camera in use | none | Only *whether* an app is capturing (the same signal as the orange/green dot), and its bundle id. Never audio or video |

Accessibility also lets NotchPing move the banner window off-screen, close banners, press their buttons and
type replies. It does so only for Notification Center, and replies are sent only when you press Send in the notch.

## What NotchPing stores

- **History** (optional, on by default): the last 50 notifications from the last 3 days in
  `~/Library/Application Support/NotchPing/history.json`, mode `0600` in a `0700` folder. It is plain text:
  turn it off in Settings → General to delete it.
- **Token**: `~/Library/Application Support/NotchPing/token` (mode `0600`), see below.
- **Preferences**: `UserDefaults` (mode, rules, the names of apps that sent notifications).

## Network

NotchPing makes **no outgoing connections**. Its local server:

- listens only on the loopback interface (`127.0.0.1`), port 7878;
- requires `Authorization: Bearer <token>` on every request except `GET /health`. The token is random
  (256 bits), created on first launch and readable only by your user;
- rejects requests sent by web pages (`Origin` header) and requests to a non-loopback `Host`
  (DNS rebinding);
- never returns notification text: `/status` only reports counters, states and timings.

Any process running as your user can read the token and send notifications to the notch. That is by design
(it is how scripts use it) and grants no access to your existing notifications.

## Reporting a vulnerability

Please open a private security advisory on GitHub ("Security" tab → "Report a vulnerability") instead of a
public issue. Include the macOS version and steps to reproduce.
