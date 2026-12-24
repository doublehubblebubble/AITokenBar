#if os(macOS)
import Foundation
import ServiceManagement

enum LaunchAtLogin {
    static func apply(_ enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Registration fails for unsigned local builds; the toggle stays best-effort.
        }
    }
}
#endif
