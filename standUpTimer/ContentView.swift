//
//  ContentView.swift
//  standUpTimer
//
//  Created by Julian Garcia on 6/29/26.
//

import SwiftUI
import AppKit
import KeyboardShortcuts

// MARK: - Menu Contents
//
// Rendered inside the MenuBarExtra dropdown (.menu style supports Text,
// Button, Toggle, Divider — all we need).

struct ContentView: View {
    @EnvironmentObject private var timer: TimerManager
    @EnvironmentObject private var login: LoginManager
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        if timer.didFinish {
            Text("⏰ Time's up — stand up!")
            Button("Restart Timer") { timer.restart() }
        } else {
            Text(timer.isRunning ? "Timer active" : "Timer paused")

            if timer.isRunning {
                Button("Pause") { timer.pause() }
            } else {
                Button("Resume") { timer.start() }
            }

            Button("Reset to \(timer.standUpIntervalDisplay)") { timer.restart() }
        }

        Divider()
        
        Button("Settings...") { openSettings() }
        
        Divider()

        // Custom binding routes the toggle through setEnabled, which re-reads
        // the real system status so the checkmark never lies.
        Toggle("Launch at Login", isOn: Binding(
            get: { login.isEnabled },
            set: { login.setEnabled($0) }
        ))

        Divider()

        Button("Quit") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}
