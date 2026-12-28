# NotchPing

Your Mac's notifications, in the notch. NotchPing turns the MacBook notch into a small "Dynamic Island" for
macOS notifications: they pop up from the notch, stay in a list you open by hovering, and keep their native
buttons — including **quick reply** for apps like WhatsApp and Telegram.

> Español: [README.es.md](README.es.md)

<p align="center"><img src="docs/images/peek.png" alt="A notification pops up from the notch" width="720"></p>

| | |
|---|---|
| ![Hover to see the list, with each notification's native buttons](docs/images/list.png) | ![Reply without leaving what you are doing](docs/images/reply.png) |
| Hover to see the list, with each notification's native buttons | Reply without leaving what you are doing |
| ![At rest: unread count and the apps they came from](docs/images/idle.png) | ![Settings](docs/images/settings.png) |
| At rest: unread count and the apps they came from | Settings |

- **Instant**: reads the native banner as soon as macOS shows it (~0.3 s) and hides it, so you see it once.
- **Native buttons and quick reply**: Reply, Mark as read, Snooze… right from the notch.
- **Modes**: Normal, No popup, Private (text hidden until clicked) and Paused, plus separate modes for calls and
  for screen sharing.
- **Call aware** (optional, off by default): detects when an app is using the microphone or camera and applies
  the call mode.
- **Screen sharing aware**: while your screen is shared, recorded or mirrored (Teams, Meet, Zoom, QuickTime…),
  applies the sharing mode (Private by default), at the same moment macOS hides its own notifications.
- **Per-app rules**: mute an app always, or only during calls.
- **Light**: ~0.5–1% of one core when idle, ~50 MB of memory.
- **Scriptable**: send your own notifications from scripts with the `notch` CLI or a local HTTP API.

Requires macOS 14 or later. Works on any Mac; on screens without a notch it draws one when there is something to show.

## Install

1. Download **NotchPing-x.y.z.dmg** from [Releases](../../releases/latest), open it and drag NotchPing to Applications.
2. Open NotchPing. NotchPing is not notarized by Apple (that needs a paid developer account), so macOS blocks
   the first launch: go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
3. Grant the permissions below.

Releases are signed with the same certificate, so updates keep the permissions.

### Build from source

With Xcode or the Command Line Tools (Swift 6):

```sh
git clone https://github.com/adrian2518/NotchPing.git && cd NotchPing
./scripts/bundle.sh            # builds build/NotchPing.app and build/notch
open build/NotchPing.app
```

See [CONTRIBUTING.md](CONTRIBUTING.md#signing) to sign it with a stable identity, so macOS keeps its
permissions when you rebuild.

## Permissions

NotchPing works with what you grant it:

| Permission | What for | Without it |
|---|---|---|
| **Accessibility** | Read banners instantly, hide the native banner, use its buttons and reply | Notifications arrive ~5 s late, the native banner also shows, no buttons |
| **Full Disk Access** | Read the Notification Center database: source app, icons, notifications that arrive without a banner | Only banners are seen |

Both are in **System Settings → Privacy & Security** (on macOS 27.3 Accessibility is under
“System & App Protection Override”). Settings → Permissions shows what is missing.

**What NotchPing does with your data**: everything stays on your Mac. It never sends anything over the network.
See [SECURITY.md](SECURITY.md) for details, including the optional on-disk history.

## Using it

- **Hover** the notch to open the list. Click a notification to open its app; in WhatsApp,
  Telegram, Messages and Signal that clears every notification from the same chat, and so does replying.
- **Settings**: from the menu bar icon, or open NotchPing again from Applications or Spotlight
  (handy if you hide the menu bar icon).
- **Quick reply**: when a notification has Reply, type in the notch and press Return. Buttons are available
  for about 20 s after the notification arrives, or as long as you are looking at the notch or typing.
- Calls, permission prompts and verification codes keep their native banner, so they always work.

## Sending your own notifications

```sh
cp build/notch /usr/local/bin/
notch -a Terminal -i hammer.fill "Build finished" "0 errors"
notch --status        # diagnostics (JSON)
```

Or over HTTP. The server only listens on `127.0.0.1` and needs the token NotchPing creates on first launch:

```sh
TOKEN=$(cat ~/Library/Application\ Support/NotchPing/token)
curl -s -X POST http://127.0.0.1:7878/notify \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"title":"Hello","body":"from curl","app":"Mail"}'
```

Fields: `title` (required), `body`, `app`, `icon` (SF Symbol), `bundleId`, `duration` (seconds).
The port is 7878; change it with `NOTCHPING_PORT`.

## How it works

NotchPing combines three sources: the native banners (via Accessibility), the Notification Center database
(via Full Disk Access) and its local server. The same notification usually arrives from the banner first and
from the database ~5 s later; both are merged. Banners with buttons are kept alive off-screen so the notch can
press them. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

NotchPing relies on how Notification Center works internally, which Apple does not document and may change
in any macOS release. It has been tested on macOS 27.3.

## Contributing

Bug reports, translations and support for more apps are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
