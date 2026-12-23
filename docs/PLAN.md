# AITokenBar MVP plan

Ultra-lightweight macOS 14+ menu bar tracker. Local-first, zero third-party packages, simplest possible UI.

## Architecture

```
AITokenBarCore   Foundation only. Models, providers, incremental JSONL, HTTP, snapshot/settings I/O.
AITokenBarApp    macOS 14+: NSStatusItem, lazy NSPopover, Settings window, Keychain, SMAppService.
AITokenBarCoreTests  Synthetic fixtures only. Runs on Linux and macOS.
```

`AITokenBarApp` sources are wrapped in `#if os(macOS)` plus a tiny Linux stub so `swift build` / `swift test` work on Linux CI agents that only compile the core.

### UI host: `NSStatusItem` + lazy `NSPopover`

`MenuBarExtra(.window)` keeps a SwiftUI scene alive and is harder to tear down. This app uses:

- `NSStatusItem` for the short menu bar label, with `autosaveName`, `isVisible = true`, and a first-seen preferred position toward the right edge. Existing Command-drag order is never overwritten.
- Default label is notch-compact (`AI 62% $652`), drawn as a template image with a thin rounded-rectangle outline around the `AI` prefix and values. Icon-only uses a bare template SF Symbol. Full figures stay in the tooltip and popover.
- Overflow is detected read-only from an empty status-item window frame. No extra polling timer.
- `NSPopover` whose `NSHostingController` is created on open and released on close (`contentViewController = nil`).
- No animations, no charts, no background SwiftUI rendering while the popover is closed.

Settings is a single resizable `NSWindow` created on demand, with a grouped scrolling form and a sticky Save / Re-detect bar.

## UX polish (this pass)

- Settings uses a grouped form so every section stays reachable, with short labels and wrapped helper text. The window opens at 520×620, keeps the Save / Re-detect bar fully visible, and does not restore a too-small cached frame.
- New users start with live local discovery: Claude Code, Codex CLI, Antigravity `agy`, Grok CLI, and Ollama (default off). Manual percent sliders and the Manual Web Subscriptions section are removed.
- **+ Add AI Vendor** is visible in the Settings toolbar and the Connected Vendors header, above the 620 pt fold, and opens a sheet with two modes: **API Key** (built-in vendor catalog picker plus a Custom HTTPS row) and **Local CLI Login**. Keys stay in Keychain. Custom endpoints must be HTTPS, except localhost / `127.0.0.1` for testing.
- Detected-on-this-Mac status badges stay fully legible next to each title. Settings does not auto-focus the Budget USD field on open.
- Unknown provider IDs and legacy manual rows in older `settings.json` files are ignored. Ollama stays default-off. RunPod stays out of defaults and the Settings UI.
- The popover grows with the account list up to a scrollable max height so the last row is not clipped.
- Local CLI probes run only during detection and the existing refresh. They never read auth files or call private endpoints.

### Persistence

Codable JSON files under Application Support (`snapshot.json`, `settings.json`, `cursors.json`). No SwiftData, no SQLite. Snapshots are small (one row per enabled account). File cursors store `mtime`, `size`, and byte `offset` per JSONL path.

API keys live only in the macOS Keychain (`Security.framework`). Settings export/import never includes secrets.

## CPU / RAM choices

| Choice | Why |
| --- | --- |
| Check `mtime` + `size` before opening a log | Unchanged files are never read. |
| Seek to stored byte offset | Only newly appended JSONL lines are parsed. |
| Stream lines; drop each line after parse | No retained log buffers. |
| Claude Code: count once per `message.id`, keep max `output_tokens` | One API reply is split across lines. |
| Codex: last `token_count.rate_limits` with a window wins | Trailing empty snapshots are ignored. |
| Skip disabled providers entirely | No disk or HTTP work for unused accounts. |
| Coalesced `Timer` with ~20% tolerance, default 5 min | Idle CPU stays near 0%. |
| HTTP timeout 8 s; cancel in-flight refresh | Snappy UI, no hung polls. |
| Load cached snapshot at launch | Popover opens instantly; refresh is async off the main thread. |
| Pause timer on sleep; refresh on wake | No work while the machine is asleep. |

## Providers

**Detected on this Mac (zero keys)**  
Claude Code `~/.claude/projects/**/*.jsonl`, Codex CLI `$CODEX_HOME/sessions` or `~/.codex/sessions`, Antigravity `agy usage --json`, Grok CLI `grok usage --json`, and Ollama `GET /api/ps` + `/api/tags` (default off, `http://localhost:11434`).

Antigravity resolves `~/.gemini/bin/agy` first, then `PATH`, `/opt/homebrew/bin/agy`, and `/usr/local/bin/agy`. A candidate that fails with an unknown subcommand or non-zero exit falls through to the next executable. `percentUsed = min(100, max(0, (1.0 - remaining_fraction) * 100.0))`. Older `agy` builds without `usage` show `Found — run agy update for quota` in Settings and stay silent in the popover.

Grok CLI resolves `~/.grok/bin/grok`, then `PATH`, `/opt/homebrew/bin/grok`, and `/usr/local/bin/grok`. Current builds that exit 1 with plan usage unavailable stay silent in the popover; Settings shows `Found · CLI plan usage not available yet`. A small forward-compatible JSON parser accepts a future exit-0 payload. The app never reads `~/.grok/auth.json` or any other credential file.

**+ Add AI Vendor — API Key catalog**  
The sheet lists well-known vendors so the user picks a name and pastes a read-only key. All presets are HTTPS GET with `Authorization: Bearer <key>` stored in Keychain:

1. OpenAI Org Usage — existing org usage/cost reports (Admin key).
2. Anthropic Org Usage — existing org usage/cost reports (Admin key).
3. xAI / Grok API prepaid balance — `GET https://management-api.x.ai/v1/billing/teams/{team_id}/prepaid/balance`. Response `total.val` is USD cents as a string; negative means remaining credit (`"-1000"` = `$10.00`). Label: API prepaid balance only (not X Subscription weekly pool).
4. DeepSeek — `GET https://api.deepseek.com/user/balance`. Display each `balance_infos[].total_balance` with its currency.
5. Kimi / Moonshot Global — `GET https://api.moonshot.ai/v1/users/me/balance`. `data.available_balance` in USD.
6. Kimi / Moonshot China — `GET https://api.moonshot.cn/v1/users/me/balance`. Same schema, CNY.
7. OpenRouter API key usage — `GET https://openrouter.ai/api/v1/key`. Show `limit_remaining` when present, otherwise `usage_monthly` / `usage`.
8. OpenRouter account credits — `GET https://openrouter.ai/api/v1/credits`. Remaining = `total_credits - total_usage`.
9. SiliconFlow Global — `GET https://api.siliconflow.com/v1/user/info`. Display `data.totalBalance`.
10. SiliconFlow China — `GET https://api.siliconflow.cn/v1/user/info`. Same schema.
11. Cursor Teams / Enterprise — `POST https://api.cursor.com/teams/spend` with Basic auth (`Authorization: Basic <base64(Admin API Key + ":")>`), body `{"page":1,"pageSize":100}` plus optional `searchTerm`. Sum `teamMemberSpend[]` using `overallSpendCents` when present, otherwise `(includedSpendCents ?? 0) + (spendCents ?? 0)`, divide by 100. Cap pagination at 5 pages. Label: Teams / Enterprise Admin API only (personal accounts have no official usage API). Never persist member emails, names, or profile URLs. Never read local Cursor session stores or browser cookies.
12. Custom HTTPS API — Name, HTTPS URL, optional Bearer key, optional JSON dot-path, optional currency label. Auto-extracts common numeric fields when the path is empty.

**+ Add AI Vendor — Local CLI Login**  
Lists Claude Code, Codex CLI, Antigravity (`agy`), Grok CLI, and Ollama with Detected / Update needed / Not found. Offers Copy Command / Open Terminal with the official command (`claude`, `codex`, `agy update`, `agy`, `grok`, `ollama`) and Re-detect. The app never asks for passwords or scrapes browser/CLI auth tokens.

HTTP goes through `HTTPTransport` so tests inject a mock. CLI probes go through `CLICommandRunning`. No live network in unit tests.

## Test strategy

- Incremental resume: unchanged file parses 0 bytes; one appended line parses only that line; truncated file resets the cursor.
- Claude Code dedup by `message.id`.
- Codex `rate_limits` primary/secondary windows and last-good snapshot.
- Mock HTTP for Ollama, OpenAI, Anthropic, xAI cents sign convention, DeepSeek, Kimi Global/China, OpenRouter key/credits, SiliconFlow, Cursor Teams spend (pooled and per-member cents, optional searchTerm, Basic auth, empty/401/403, no identity leaks), and Custom HTTPS success, validation, and error paths.
- Antigravity parser for the `agy` usage schema (multiple groups/buckets, remaining fractions `0` / `1` / `0.42`, ISO-8601 reset) and candidate binary fallback. Grok CLI silent unsupported fallback, forward-compatible JSON, and missing binary.
- Default provider toggles, legacy settings migration that ignores unknown IDs and leftover manual rows, vendor catalog CRUD, Settings free of manual percent sliders, and local detection helpers.
- Menu bar label formats, including the `AI` prefix, notch-compact whole-dollar text, empty-figure `"AI"` (never `"AI AI"`), and unknown-format decode fallback. The subtle template border is AppKit-only and is smoke-built with the macOS app. Progress tint thresholds (65% / 85%); settings export strips nothing secret because secrets are never in settings.
- Privacy scan in CI: API key prefixes, emails, RFC1918 addresses.

macOS UI is smoke-built with `scripts/build-app.sh` on a Mac. Linux runs core tests only. CI uses a current GitHub-hosted macOS runner (`macos-15`) because the `macos-14` image was retired in November 2026; the app still targets macOS 14+.
