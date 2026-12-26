# 0005. Local HTTP server on loopback, with a bearer token

- Status: Accepted
- Date: 2026-12-26

## Context

Scripts and the `notch` CLI need a way to send notifications to the running app, and the developer needs
diagnostics. HTTP on localhost is the easiest thing to call from any language (`curl`). But "localhost only"
is not a security boundary: any local process can connect, web pages can send requests to `127.0.0.1`, and DNS
rebinding can make a page's own origin resolve to it. The first version also returned diagnostics that could
include notification text.

## Decision

Keep the HTTP server, hardened:

- listen only on the loopback interface (`requiredInterfaceType = .loopback`), port 7878 (`NOTCHPING_PORT`);
- require `Authorization: Bearer <token>` on everything except `GET /health`. The token is 256 random bits in
  `~/Library/Application Support/NotchPing/token`, mode 0600, created on first launch and read by the CLI;
- reject requests with an `Origin` header (browsers) or a non-loopback `Host` (DNS rebinding);
- cap request size and payload fields; never return notification text.

The checks live in `RequestGuard` (Core, unit-tested).

## Alternatives considered

- **No server, only the CLI via a Unix domain socket or XPC** — safer by default, but loses `curl` and any
  language without socket support; the token gives similar protection.
- **Distributed notifications / AppleScript** — no authentication at all, harder to use from scripts.
- **No authentication** — any web page could spam the notch and read diagnostics.

## Consequences

- Breaking change for existing scripts: they must send the token (documented in the README).
- Any process running as the same user can read the token. That is intended: it grants sending notifications,
  not reading existing ones.
