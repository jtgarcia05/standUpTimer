//
//  LoginManager.swift
//  standUpTimer
//
//  Created by Julian Garcia on 6/29/26.
//

import SwiftUI
import ServiceManagement   // SMAppService — macOS 13+
internal import Combine

// MARK: - Launch at Login
//
// Modern (Ventura+) login-item registration. `SMAppService.mainApp` registers
// THIS app itself as a login item — no separate helper bundle required, which
// is the old SMLoginItemSetEnabled dance you can now skip entirely.
//
// We never let `isEnabled` drift from reality: after every register/unregister
// we re-read the system status as the source of truth.

@MainActor
final class LoginManager: ObservableObject {
    let objectWillChange: ObservableObjectPublisher
    

    @Published private(set) var isEnabled: Bool

    init() {
        isEnabled = (SMAppService.mainApp.status == .enabled)
        self.objectWillChange = .init()
    }

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
        } catch {
            print("Launch-at-login update failed: \(error.localizedDescription)")
        }
        // Reflect ground truth — handles .requiresApproval, failures, etc.
        isEnabled = (SMAppService.mainApp.status == .enabled)
    }
}
