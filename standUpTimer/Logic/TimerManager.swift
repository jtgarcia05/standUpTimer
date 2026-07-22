//
//  TimerManager.swift
//  standUpTimer
//
//  Created by Julian Garcia on 6/29/26.
//

import SwiftUI
internal import Combine
import AppKit   // NSWorkspace sleep/wake notifications
import KeyboardShortcuts

// MARK: - Timer State / Logic
//
// Countdown is DEADLINE-DRIVEN, not tick-counting. We store a wall-clock
// target Date and compute remaining time by comparing against the real clock
// every tick. That's what makes it survive sleep: when the Mac wakes, the very
// next comparison reflects all the time that actually elapsed — a plain
// "subtract 1 each second" Timer would not, because Timer coalesces the fires
// it missed during sleep into a single fire on wake.

@MainActor
final class TimerManager: ObservableObject {

    private var standUpInterval: Int {
        let minutes = UserDefaults.standard.integer(forKey: "standUpIntervalMinutes")
        return (minutes == 0 ? 30 : minutes) * 60
    }
    
    var standUpIntervalMinutes: Int {
        let minutes = UserDefaults.standard.integer(forKey: "standUpIntervalMinutes")
        return minutes == 0 ? 30 : minutes
    }
    
    var standUpIntervalDisplay: String {
        String(format: "%02d:00", standUpIntervalMinutes)
    }

    // sleep shorter than this is considered trivial and the user will deal with the false notification to stand up, but sleep longer than this indicates the user is starting a new days so it resets the timer when the user wakes the computer
    static let sleepResetThreshold: TimeInterval = 60 * 60

    // MARK: Published state
    @Published private(set) var remainingSeconds: Int
    @Published private(set) var isRunning: Bool = false
    @Published private(set) var didFinish: Bool = false

    // MARK: Private
    private var tickTask: Task<Void, Never>?          // drives the 1s UI refresh
    private var deadline: Date?                       // wall-clock target
    private var sleepStartedAt: Date?                 // set on willSleep, read on wake
    private let notifications = NotificationManager()
    private let workspaceCenter = NSWorkspace.shared.notificationCenter
    private var observerTokens: [NSObjectProtocol] = []

    // MARK: Init / Deinit
    init() {
        remainingSeconds = UserDefaults.standard.object(forKey: "standUpIntervalMinutes") as? Int ?? 30
        remainingSeconds *= 60
        KeyboardShortcuts.onKeyUp(for: .restartTimer) { [weak self] in
            guard let self, self.didFinish else { return }
            self.restart()
        }
        notifications.requestAuthorization()
        notifications.onRestart = { [weak self] in self?.restart() }
        registerSleepWakeObservers()
        start()   // requirement #2: fresh 30-minute countdown on launch
    }

    deinit {
        observerTokens.forEach { workspaceCenter.removeObserver($0) }
    }

    // MARK: - Intents

    /// Begins or resumes counting from the current remainingSeconds.
    func start() {
        guard !isRunning else { return }
        if remainingSeconds <= 0 { remainingSeconds = standUpInterval }
        didFinish = false
        isRunning = true
        deadline = Date().addingTimeInterval(TimeInterval(remainingSeconds))
        scheduleTicker()
    }

    /// Pauses; freezes remainingSeconds and drops the deadline so wall-clock
    /// time stops counting against us.
    func pause() {
        isRunning = false
        deadline = nil
        invalidateTicker()
    }

    /// Full reset to 30:00 and immediately starts over.
    func restart() {
        invalidateTicker()
        remainingSeconds = standUpInterval
        didFinish = false
        isRunning = true
        deadline = Date().addingTimeInterval(TimeInterval(standUpInterval))
        scheduleTicker()
    }

    /// Full reset to 30:00 but stays paused.
    func reset() {
        invalidateTicker()
        remainingSeconds = standUpInterval
        didFinish = false
        isRunning = false
        deadline = nil
    }

    // MARK: - Ticking

    private func scheduleTicker() {
        invalidateTicker()
        // A Task loop instead of Timer: its body inherits this class's
        // @MainActor isolation, so calling tick() crosses no concurrency
        // boundary and Swift 6 strict-concurrency stays satisfied. Bonus: it
        // keeps pulsing while the menu is open (no run-loop-mode caveat), and
        // with the default ContinuousClock it resumes correctly after wake.
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                self.tick()
            }
        }
    }

    private func invalidateTicker() {
        tickTask?.cancel()
        tickTask = nil
    }

    /// Derives remaining time from the deadline rather than decrementing —
    /// this is the line that makes sleep "just work."
    private func tick() {
        guard isRunning, let deadline else { return }
        let secondsLeft = Int(deadline.timeIntervalSinceNow.rounded())
        remainingSeconds = max(0, secondsLeft)
        if secondsLeft <= 0 { fire() }
    }

    /// Hit zero: notify, then pause and wait (requirement #6).
    private func fire() {
        invalidateTicker()
        isRunning = false
        didFinish = true
        deadline = nil
        notifications.sendStandUpNotification()
    }

    // MARK: - Sleep / Wake

    private func registerSleepWakeObservers() {
        // We registered on .main, so these blocks truly run on the main thread.
        // assumeIsolated lets us call the @MainActor methods synchronously — no
        // nested Task, no concurrent self capture for Swift 6 to complain about.
        let wakeToken = workspaceCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleWake() }
        }

        let sleepToken = workspaceCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleSleep() }
        }

        observerTokens.append(contentsOf: [wakeToken, sleepToken])
    }

    /// System is about to sleep — note when, so wake can measure the duration.
    private func handleSleep() {
        sleepStartedAt = Date()
    }

    private func handleWake() {
        guard isRunning, let deadline else { return }

        // How long were we actually asleep? (willSleep may not have fired in
        // some edge cases — if so we treat it as a short sleep and keep going,
        // which is the safe, old behavior.)
        let sleptFor = sleepStartedAt.map { Date().timeIntervalSince($0) } ?? 0
        sleepStartedAt = nil

        if sleptFor >= Self.sleepResetThreshold {
            // Long sleep → you almost certainly left the desk. Don't fire a
            // stale "stand up!"; start a fresh 30:00 for when you sit back down.
            restart()
            return
        }

        // Short sleep → treat as continuous sitting. The wall-clock deadline
        // already accounts for the elapsed time.
        if deadline.timeIntervalSinceNow <= 0 {
            // The 30 minutes elapsed during the (short) sleep → remind now
            // rather than waiting up to a tick for the comparison to catch up.
            fire()
        } else {
            scheduleTicker()
            tick()
        }
    }

    // MARK: - Display helpers
    var formattedTime: String {
        String(format: "%02d:%02d", remainingSeconds / 60, remainingSeconds % 60)
    }
    var menuBarTitle: String { didFinish ? "Stand up!" : formattedTime }
    var menuBarSymbol: String { didFinish ? "figure.stand" : "timer" }
}
