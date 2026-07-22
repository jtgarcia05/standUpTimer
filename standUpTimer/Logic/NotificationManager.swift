//
//  NotificationManager.swift
//  standUpTimer
//
//  Created by Julian Garcia on 6/29/26.
//

import Foundation
import UserNotifications

// MARK: - Notification Manager
//
// Owns everything UserNotifications-related:
//   • requesting permission
//   • registering the actionable category + custom button
//   • firing the notification
//   • catching the button tap via UNUserNotificationCenterDelegate
//
// It sets itself as the center's delegate inside init(), which runs at app
// launch (TimerManager creates it) — well before any notification is ever
// delivered, which is the requirement for the delegate to receive responses.

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {

    // Identifiers (string constants kept in one place).
    private let categoryID = "STANDUP_REMINDER"
    private let restartActionID = "RESTART_TIMER_ACTION"
    private let notificationID = "STANDUP_NOTIFICATION"

    /// Invoked on the main actor when the user taps the restart button.
    /// TimerManager assigns this to point at its `restart()` method.
    var onRestart: (@MainActor () -> Void)?

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
        registerCategory()
    }

    // MARK: - Permissions

    func requestAuthorization() {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
                if let error {
                    print("Notification auth error: \(error.localizedDescription)")
                } else {
                    print("Notification permission granted: \(granted)")
                }
            }
    }

    // MARK: - Category + custom action

    private func registerCategory() {
        // The custom actionable button. Options are empty so the tap is handled
        // in the background without trying to bring a (nonexistent) window
        // forward. Use `.foreground` instead if you ever want it to activate.
        let restartAction = UNNotificationAction(
            identifier: restartActionID,
            title: "I'm Sitting Down",
            options: []
        )

        let category = UNNotificationCategory(
            identifier: categoryID,
            actions: [restartAction],
            intentIdentifiers: [],
            options: []
        )

        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    // MARK: - Firing the notification

    func sendStandUpNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Time to Stand Up"
        content.body  = "You've been sitting for 30 minutes — take a quick break!"
        content.sound = .default
        // Linking to the category is what makes the custom button appear.
        content.categoryIdentifier = categoryID

        // nil trigger => deliver immediately.
        let request = UNNotificationRequest(
            identifier: notificationID,
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                print("Failed to deliver notification: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// Ensures the banner + sound show even though we're a background agent.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    /// Handles taps on the notification and its custom action button.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {

        if response.actionIdentifier == restartActionID {
            // Requirement #5: reset to selected time and start over automatically.
            Task { @MainActor [weak self] in
                self?.onRestart?()
            }
        }
        // Requirement #6: for a dismiss (.dismissAction) or a plain body tap
        // (.defaultAction) we deliberately do nothing — the timer stays paused
        // until the user touches the menu bar icon.

        completionHandler()
    }
}
