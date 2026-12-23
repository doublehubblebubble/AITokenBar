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

- Settings uses a grouped form so every section stays reachable, with short labels and wrapped helper text.
- New users start with zero-key local detection: Claude Code, Codex CLI, optional Orca, and Ollama (default off). Manual web subscriptions and org API keys stay collapsed.
- Optional Orca reads `account list --json` only during the existing refresh. Missing Orca is silent. Quota rows stay in the popover; the menu bar still prefers local CLI percent and cost.
- RunPod is removed from defaults and the Settings UI. Older `settings.json` files that still mention `runpod` or omit `orca` continue to load.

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
Claude Code `~/.claude/projects/**/*.jsonl`, Codex CLI `$CODEX_HOME/sessions` or `~/.codex/sessions`, optional Orca `account list --json` when the local CLI is installed, and Ollama `GET /api/ps` + `/api/tags` (default off, `http://localhost:11434`). Missing Orca is skipped with no error row.

**Manual web subscriptions**  
Cursor, ChatGPT, Claude, and Grok percent, reset time, and dashboard link. Collapsed by default.

**Advanced read-only API keys**  
OpenAI Org Usage/Costs and Anthropic Org usage/cost reports. Optional prepaid ledger. Individual subscriptions do not need these keys.

HTTP goes through `HTTPTransport` so tests inject a mock. No live network in unit tests.

## Test strategy

- Incremental resume: unchanged file parses 0 bytes; one appended line parses only that line; truncated file resets the cursor.
- Claude Code dedup by `message.id`.
- Codex `rate_limits` primary/secondary windows and last-good snapshot.
- Mock HTTP for Ollama, OpenAI, and Anthropic success and error paths.
- Orca JSON parsing, absent or malformed Orca output, default provider toggles, legacy settings migration, and local detection helpers.
- Menu bar label formats, including the `AI` prefix, notch-compact whole-dollar text, empty-figure `"AI"` (never `"AI AI"`), and unknown-format decode fallback. The subtle template border is AppKit-only and is smoke-built with the macOS app. Progress tint thresholds (65% / 85%); settings export strips nothing secret because secrets are never in settings.
- Privacy scan in CI: API key prefixes, emails, RFC1918 addresses.

macOS UI is smoke-built with `scripts/build-app.sh` on a Mac. Linux runs core tests only. CI uses a current GitHub-hosted macOS runner (`macos-15`) because the `macos-14` image was retired in November 2026; the app still targets macOS 14+.
