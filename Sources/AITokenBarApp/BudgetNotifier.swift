#if os(macOS)
import Foundation
import UserNotifications
import AITokenBarCore

enum BudgetNotifier {
    static func notifyIfNeeded(snapshot: UsageSnapshot, settings: AppSettings) {
        guard settings.budgetNotificationsEnabled,
              let budget = settings.monthlyBudgetUSD,
              budget > 0 else { return }
        let spent = MenuBarLabel.totalCost(snapshot.accounts) ?? 0
        guard spent >= budget else { return }

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "AITokenBar budget"
            content.body = String(format: "Monthly spend reached $%.2f of $%.2f.", spent, budget)
            let request = UNNotificationRequest(
                identifier: "aitokenbar.budget.\(MonthClock.key())",
                content: content,
                trigger: nil
            )
            center.add(request, withCompletionHandler: nil)
        }
    }
}
#endif
