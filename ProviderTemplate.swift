// Contributor example. The compiled copy lives at
// Sources/AITokenBarCore/ProviderTemplate.swift
//
// 1. Copy ExampleUsageProvider and give it a stable id.
// 2. Read secrets only through CredentialProviding (macOS Keychain in the app).
// 3. Perform HTTP only through HTTPTransport so tests can inject MockTransport.
// 4. Register the provider in ProviderCatalog.makeEnabled.
// 5. Never commit API keys, emails, private LAN IPs, or real log files.
