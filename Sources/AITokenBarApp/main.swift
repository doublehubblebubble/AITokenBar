import Foundation

#if os(macOS)
import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
#else
print("AITokenBar is a macOS 14+ menu bar app. Build and run it on macOS.")
#endif
