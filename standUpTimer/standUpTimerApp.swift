//
//  standUpTimerApp.swift
//  standUpTimer
//
//  Created by Julian Garcia on 6/29/26.
//

import SwiftUI
import KeyboardShortcuts

// MARK: - App Entry Point
//
// Only scene is a MenuBarExtra — no WindowGroup. Pair with `LSUIElement = YES`
// in Info.plist for a true Dock-less menu-bar agent. Requires macOS 13+.

@main
struct StandUpTimerApp: App {

    @StateObject private var timer = TimerManager()
    @StateObject private var login = LoginManager()
    
 

    var body: some Scene {
        MenuBarExtra {
            ContentView()
                .environmentObject(timer)
                .environmentObject(login)
        } label: {
            // Live status-bar label. We interpolate the SF Symbol INTO a Text
            // rather than using Label, because a Label in MenuBarExtra can
            // collapse to icon-only — a Text always renders the countdown.
            // .monospacedDigit() keeps the width from twitching each second.
            Text("\(Image(systemName: timer.menuBarSymbol))  \(timer.menuBarTitle)")
                .monospacedDigit()
        }
        .menuBarExtraStyle(.menu)
        
        Settings {
            SettingsView()
                .environmentObject(timer)
        }
    }
}
