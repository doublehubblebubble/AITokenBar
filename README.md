# AITokenBar

Ultra-lightweight macOS 14+ menu bar tracker for AI usage. Local-first, zero third-party packages, and a deliberately small UI.

## What it shows

- A short menu bar label prefixed with `AI` and framed by a thin outline (for example `AI 62% $652`): notch compact (default), percent + cost, percent only, cost only, or icon only.
- A compact popover listing enabled accounts with a thin progress bar, the key figure, and the reset time in your local timezone.
- A Settings window that starts with live local detection, then connected vendors added from a built-in catalog.

No charts, no multi-tab dashboard, no Electron.

## Privacy

- Local CLI logs stay on this Mac. Nothing is uploaded.
- API keys are stored only in the macOS Keychain.
- Settings export never includes Keychain secrets.
- Disabled providers are not scanned or polled.

## Providers

**Detected on this Mac — no API keys**

- Claude Code: incremental read of `~/.claude/projects/**/*.jsonl`
- Codex CLI: `$CODEX_HOME/sessions/**/*.jsonl` or `~/.codex/sessions/**/*.jsonl`, including `token_count.rate_limits`
- Antigravity CLI: `agy usage --json` when `agy` is installed
- Grok CLI: quiet `grok usage --json` probe when `grok` is installed
- Ollama: off by default. When enabled, `GET /api/ps` and `GET /api/tags` (default `http://localhost:11434`)

## How to add a new AI provider

1. In Settings, click **+ Add AI Vendor**. Pick a catalog vendor and paste a read-only key, choose **Custom** for any HTTPS JSON endpoint, or use **Local CLI Login** to finish signing in to Claude Code, Codex, Antigravity, Grok, or Ollama.
2. If the service has local logs or an official read-only API, add a small standalone `UsageProvider` under `Sources/AITokenBarCore/Providers/`. Keep it Foundation-only, with zero third-party app dependencies.

**Catalog API keys (read-only)**

OpenAI Org, Anthropic Org, xAI prepaid API balance, DeepSeek, Kimi / Moonshot, OpenRouter, SiliconFlow, Cursor Teams / Enterprise Admin API, or a custom HTTPS endpoint. Keys stay in the macOS Keychain. Personal Cursor accounts have no official usage API.

## Resource use

- Cached snapshot loads at launch so the popover can open immediately.
- JSONL files are skipped when `mtime` and `size` are unchanged; otherwise only newly appended bytes are parsed.
- Refresh uses a coalesced timer (default 5 minutes) with tolerance. HTTP timeout is 8 seconds.
- Popover SwiftUI content is created on open and released on close.

## Notched displays and macOS 27

The default label is compact (`AI 62% $652`, with a thin outline) so it is less likely to be collapsed by `MenuBarAgent`. If AITokenBar is hidden behind the `«` overflow chevron, click `«` and Command-drag the item toward the right. Also confirm **System Settings → Menu Bar → Allow in the Menu Bar** is enabled for AITokenBar.

## Build and run

Requires macOS 14+ and Swift 5.9+.

```bash
swift build -c release
./scripts/build-app.sh
open dist/AITokenBar.app
```

Core unit tests also run on Linux:

```bash
swift test
```

## Screenshots

Screenshots will be added after the first signed macOS build.

## License

MIT. See [LICENSE](LICENSE).
