# ai-cloud-claude-tracker

A UI-less browser extension that watches claude.ai's own network traffic and
API responses to report message counts (per model) and usage limits (per
preset) to this workload's own operator — no popup, no options page, no
`chrome.storage` UI of any kind.

## How it works

- `entrypoints/background.ts` is the whole extension: a background service
  worker, no content scripts at all.
- `chrome.webRequest.onBeforeRequest` (non-blocking, `requestBody` only —
  no `webRequestBlocking` permission) matches Claude's own message-send
  endpoints (`.../chat_conversations/*/completion` and
  `.../retry_completion`). This is the "a message was sent" + "which model"
  signal, extracted straight from the org ID in the URL and the `model`
  field in the request body — no in-page injection, no response-body
  sniffing needed.
- Right after each detected send, `lib/claude-api.ts#fetchUsage` calls
  `GET https://claude.ai/api/organizations/{orgId}/usage` directly — a
  plain, credentialed `fetch()`, no manual cookie handling required, since
  this extension's `host_permissions` make Chrome attach the browser's
  existing session cookies automatically for a background-context request
  to an origin the extension has host permissions for. Response shape
  parsing (`lib/claude-api.ts#parseUsage`) is ported from
  [lugia19/Claude-Usage-Extension](https://github.com/lugia19/Claude-Usage-Extension)'s
  `shared/dataclasses.js`.
- `chrome.alarms` runs a periodic heartbeat (every 15 minutes) so usage
  still gets reported during idle browsing, and to guarantee the MV3
  service worker gets woken up even with no message activity at all.
- `chrome.cookies.get({name: 'lastActiveOrg', ...})` is the org-ID-discovery
  fallback for the heartbeat path, when no message has been sent yet this
  service-worker lifetime.

## Reporting target

This extension never talks to Convex, and never holds a Convex-facing
credential. It reports directly to **this workload's own operator**, via
`POST /workloads/{name}/extension/report`, authenticated by a per-workload
local secret ai-cloud-operator itself mints and owns (see
`internal/extensiontoken` and `internal/api.Server#handleExtensionReport` in
that repo). The operator then relays into Convex on its own existing
heartbeat-token channel, alongside its own kubelet-collected metrics — see
that repo's `internal/metrics.ExtensionCache`.

Both the local secret and the operator's own reachable API address arrive
via `config.json` — written directly into this unpacked extension's own
install directory by ai-cloud-operator's `install-tracker-extension` init
container, **after** `scripts/install.sh` unpacks this bundle there (see
`lib/config.ts`). This file is never part of this repo; it's the deploy-time
mechanism that turns an otherwise-generic extension bundle into one scoped
to a single workload.

## Install (manual/dev)

```
pnpm install
pnpm build            # -> .output/chrome-mv3
```

Load `.output/chrome-mv3` as an unpacked extension via `chrome://extensions`
(Developer mode) — **must be Chromium, not branded Google Chrome**.
Stable-channel Google Chrome silently ignores `--load-extension`/unpacked
loading outside Chrome for Testing; Chromium (the open-source build, e.g.
`lscr.io/linuxserver/chromium`) doesn't have that restriction — the same
finding [gojnimer-labs/ai-cloud-tracker](https://github.com/gojnimer-labs/ai-cloud-tracker)'s
own README documents.

Without a `config.json` present (the manual/dev path above never creates
one), the extension still runs — it just has nowhere to report to, and
`lib/config.ts#loadConfig` returns `null` on every call, which every caller
already treats as a normal, non-fatal state.

## Install (unattended, e.g. a container init step)

```
wget -qO- https://raw.githubusercontent.com/gojnimer-labs/ai-cloud-claude-tracker/main/scripts/install.sh | sh
```

Downloads this repo's prebuilt `extension/` directory (no Node/git needed at
install time) into `/extensions/poc` by default. Override with
`TRACKER_INSTALL_DIR`/`TRACKER_BRANCH` env vars — see `scripts/install.sh`.
This is exactly the mechanism ai-cloud-operator's own
`install-tracker-extension` init container already uses (see that repo's
`internal/catalog/tracker.go`), just pointed at this repo instead of
`gojnimer-labs/ai-cloud-tracker`.

`extension/` is a committed, prebuilt snapshot (not rebuilt by CI on every
push yet) — rebuild locally (`pnpm build`) and re-copy
`.output/chrome-mv3/*` into `extension/` after changing anything under
`entrypoints/`/`lib/`.
