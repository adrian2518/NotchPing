# 0004. Send replies through a chain of per-app strategies

- Status: Accepted
- Date: 2026-12-26

## Context

Replying from the notch means: press the banner's Reply action, wait for its text area, set the text, then
press "send". The last step differs per app:

- WhatsApp and Messages add a **Send** custom action to the banner once the field is open;
- Telegram adds nothing: the button is still called **Reply**, and pressing it again sends the text;
- other apps may put a real button labelled Send in the banner, or only accept Return.

The first implementation only knew WhatsApp's way, and Telegram failed with "Send button not found".

## Decision

`ReplySender` tries a list of `ReplySendStrategy` values in order and uses the first one that applies
(Chain of Responsibility): banner Send action → text field Send action → Send button → Reply action as send
(Telegram) → confirm the field. Supporting a new app means adding a strategy, without touching the rest.
Action names are matched by keyword in the system language (`BannerVocabulary`).

## Alternatives considered

- **Per-bundle-id code paths** — banners only carry the display name, and the same app can behave differently
  across versions; detecting the shape is more robust than naming the app.
- **Simulate the Return key** — needs keyboard focus on the banner, which AX does not allow (ADR 0003).

## Consequences

- Order matters: "Reply as send" must come after the explicit Send strategies, or it would re-open the field
  in apps that do have Send.
- Some strategies cannot confirm delivery (an AX action returning success does not prove the message was
  sent); failures are logged with the banner's action names, never its text.
- New languages need keywords in `BannerVocabulary`.
