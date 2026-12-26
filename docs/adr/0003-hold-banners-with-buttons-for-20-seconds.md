# 0003. Keep banners with buttons alive for at most 20 s

- Status: Accepted; amended by [0010](0010-open-the-reply-field-only-on-demand.md) (the field is no longer opened on arrival)
- Date: 2026-12-26

## Context

To offer a banner's buttons (Reply, Mark as read, Snooze…) in the notch, the banner must stay alive: once it
is closed, its actions are gone. Measured on macOS 27.3:

- an expanded banner (Reply pressed) does not expire by itself;
- **while one banner is held expanded, macOS shows no new banners at all** (two further messages never showed
  as banners in 125 s); they only appear in the database ~5 s later;
- `AXFocused` cannot be set (-25201) and the menu bar is not exposed via AX (-25212), so there is no way to
  unblock the queue or reply from the Notification Center panel instead.

Holding a banner therefore trades buttons on one notification for delays on the next ones.

## Decision

Hold banners with buttons for at most **20 s**, unless pinned: the user is hovering the expanded notch or typing
a reply. Then close them. A notification that arrives only through the database during that time and belongs
to the same conversation (same app and title) **shares** the held banner, so replying from either item writes
to the same chat. The bookkeeping is `HoldTracker` (unit-tested); a held banner missing for 0.4 s is gone.

## Alternatives considered

- **Hold indefinitely** — every later notification arrives ~5 s late and without buttons.
- **Release the held banner when a database-only notification arrives** — tried; both items lost their buttons.
- **Never hold** — no buttons or quick reply.

## Consequences

- Buttons disappear after ~20 s if the user does not look at the notch; the UI says so.
- A second message within 20 s from another conversation arrives without buttons.
- If macOS stops blocking the queue in a future release, the limit can be raised.
