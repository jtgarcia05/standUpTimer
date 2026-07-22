//
//  SettingsView.swift
//  standUpTimer
//
//  Created by Julian Garcia on 7/6/26.
//

import Foundation
import SwiftUI
import KeyboardShortcuts

struct SettingsView: View {
    @EnvironmentObject private var timer: TimerManager
    
    @AppStorage("standUpIntervalMinutes")
    private var standUpIntervalMinutes = 30
    
    var body: some View {
        Form {
            Stepper(
                "\(standUpIntervalMinutes) minutes",
                value: $standUpIntervalMinutes,
                in: 5...180
                    
            )
            KeyboardShortcuts.Recorder(
                "Restart Timer Shortcut",
                name: .restartTimer
            )
            .onChange(of: standUpIntervalMinutes) {
                timer.restart()
            }
        }
        .padding()
        .frame(width: 350)
    }
}
