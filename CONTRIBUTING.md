# Contributing

Thanks for helping keep AITokenBar small.

## Setup

```bash
swift test
swift build
```

On macOS you can also run `./scripts/build-app.sh`.

## Adding a provider

1. Read `ProviderTemplate.swift` and `Sources/AITokenBarCore/ProviderTemplate.swift`.
2. Add a `UsageProvider` in `Sources/AITokenBarCore/Providers/`.
3. Keep the type `Sendable`. Use `HTTPTransport` for network and `CredentialProviding` for secrets.
4. Register it in `ProviderCatalog.makeEnabled` and, if it is a catalog vendor, add a `VendorPreset`.
5. Add unit tests with synthetic fixtures and a mock transport. Do not call live APIs from tests.
6. Skip work when the provider is disabled.

## Rules

- Apple system frameworks only. No third-party packages, SwiftData, Swift Charts, Electron, or WebView.
- `AITokenBarCore` must stay Foundation-only so tests run on Linux and macOS.
- Do not commit API keys, emails, private LAN IPs, real usage logs, or personal machine paths.
- Keep the UI flat and compact. No charts.

## Pull requests

Open a PR against `main`. Do not push directly to `main`.
