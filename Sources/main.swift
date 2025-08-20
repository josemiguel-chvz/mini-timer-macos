import Cocoa
import Foundation
import UserNotifications

@MainActor
class TimerApp: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?
    var timer: Timer?
    var initalDuration: TimeInterval = 300 // 5 Minutes
    var timeRemaining: TimeInterval = 300 // Default 5 minutes
    var selectedDuration: TimeInterval = 300 // Default 5 minutes
    var minDuration: TimeInterval = 60 // 1 Minute
    var maxDuration: TimeInterval = 5400 // 1 Hour
    var isRunning = false
    var timerSlider: NSSlider?
    var timeLabel: NSTextField?
    var startPauseButton: NSButton?
    var resetButton: NSButton?
    var quitButton: NSButton?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        // Only request notification permission if we have a proper bundle
        if Bundle.main.bundleIdentifier != nil {
            Task {
                await requestNotificationPermission()
            }
        } else {
            print("Running in debug mode - notifications disabled")
        }
    }

    func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: 50)
        

        if let button = statusItem?.button {
            if let timerImage = NSImage(systemSymbolName: "timer", accessibilityDescription: "Timer") {
                button.image = timerImage
                button.imagePosition = .imageOnly
            } else {
                // Fallback to text
                button.title = "⏰"
            }
            // Initial status on bar buttion
            // button.title = "Timer: " + formatDuration(timeRemaining)
            button.action = #selector(statusItemClicked)
            button.target = self
        }

        setupMenu()
    }

    func setupMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false

        // Create custom view for slider and controls
        let containerView = NSView(frame: NSRect(x: 0, y: 0, width: 230, height: 80))

        // Slider for setting duration
        timerSlider = NSSlider(frame: NSRect(x: 10, y: 45, width: 170, height: 30))
        timerSlider?.minValue = minDuration
        timerSlider?.maxValue = maxDuration
        timerSlider?.doubleValue = selectedDuration
        timerSlider?.numberOfTickMarks = 0
        timerSlider?.isContinuous = true
        timerSlider?.target = self
        timerSlider?.action = #selector(sliderChanged(_:))
        containerView.addSubview(timerSlider!)

        // StartPause Button
        startPauseButton = NSButton(frame: NSRect(x: 180, y: 47.5, width: 30, height: 30))
        startPauseButton?.imagePosition = .imageOnly
        startPauseButton?.isBordered = false
        startPauseButton?.bezelStyle = .shadowlessSquare
        startPauseButton?.wantsLayer = true
        startPauseButton?.layer?.backgroundColor = NSColor.clear.cgColor

        // Set initial icon
        updateStartPauseButtonIcon()

        startPauseButton?.target = self
        startPauseButton?.action = #selector(toggleTimer)
        startPauseButton?.keyEquivalent = " " // Spacebar
        startPauseButton?.toolTip = isRunning ? "Pause Timer" : "Start Timer"
        containerView.addSubview(startPauseButton!)

        // Reset Button
        resetButton = NSButton(frame: NSRect(x: 200, y: 47.5, width: 30, height: 30))
        resetButton?.imagePosition = .imageOnly
        resetButton?.isBordered = false
        resetButton?.bezelStyle = .shadowlessSquare
        resetButton?.wantsLayer = true
        resetButton?.layer?.backgroundColor = NSColor.clear.cgColor

        if let resetImage = NSImage(systemSymbolName: "arrow.counterclockwise", accessibilityDescription: "Reset") {
            resetButton?.image = resetImage
        }
        resetButton?.target = self
        resetButton?.action = #selector(resetTimer)
        resetButton?.keyEquivalent = "r"
        resetButton?.toolTip = "Reset Timer"
        containerView.addSubview(resetButton!)

        timeLabel = NSTextField(labelWithString: formatTime(selectedDuration))
        timeLabel?.frame = NSRect(x: 10, y: 0, width: 220, height: 40)
        timeLabel?.alignment = .left
        timeLabel?.font = NSFont.systemFont(ofSize: 32, weight: .medium)
        timeLabel?.isEditable = false
        timeLabel?.isBordered = false
        timeLabel?.backgroundColor = .clear
        containerView.addSubview(timeLabel!)

        quitButton = NSButton(frame: NSRect(x: 200, y: 0, width: 30, height: 25))
        quitButton?.imagePosition = .imageOnly
        quitButton?.isBordered = false
        quitButton?.bezelStyle = .shadowlessSquare
        quitButton?.wantsLayer = true
        quitButton?.layer?.backgroundColor = NSColor.clear.cgColor
        
        if let quitImage = NSImage(systemSymbolName: "power", accessibilityDescription: "Quit") {
            quitButton?.image = quitImage
        }
        quitButton?.target = self
        quitButton?.action = #selector(quit)
        quitButton?.keyEquivalent = "q"
        quitButton?.toolTip = "Quit App"
        containerView.addSubview(quitButton!)

        // Add the custom view to menu
        let customMenuItem = NSMenuItem()
        customMenuItem.view = containerView
        menu.addItem(customMenuItem)
        
        statusItem?.menu = menu
        
        // Update UI state
        updateUI()
    }
    
    @objc func statusItemClicked() {
        // Menu will show automatically
    }
    
    @objc func sliderChanged(_ sender: NSSlider) {
        selectedDuration = sender.doubleValue
        timeLabel?.stringValue = formatTime(selectedDuration)
        
        // If timer is not running, update the time remaining to match slider
        if !isRunning {
            timeRemaining = selectedDuration
            updateDisplay()
            updateTimerDisplayInMenu()
        }
    }
    
    @objc func toggleTimer() {
        if isRunning {
            pauseTimer()
        } else {
            startTimer()
        }
    }
    
    func startTimer() {
        guard timeRemaining > 0 else {
            // If no time remaining, use selected duration
            timeRemaining = initalDuration
            return
        }

        isRunning = true

        // Create timer that works even when menu is open
        timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                self.timeRemaining -= 1
                self.updateDisplay()
                self.updateTimerDisplayInMenu()

                if self.timeRemaining <= 0 {
                    await self.timerCompleted()
                }
            }
        }

        // Add timer to run loop with common modes to prevent freezing
        RunLoop.current.add(timer!, forMode: .common)

        updateUI()
    }

    func pauseTimer() {
        isRunning = false
        timer?.invalidate()
        timer = nil
        updateUI()
    }
    
    @objc func resetTimer() {
        pauseTimer()
        timeRemaining = initalDuration
        updateDisplay()
        updateTimerDisplayInMenu()
        updateUI()
    }
    
    func timerCompleted() async {
        pauseTimer()
        
        // Send notification only if we have proper bundle
        if Bundle.main.bundleIdentifier != nil {
            let content = UNMutableNotificationContent()
            content.title = "Timer Finished!"
            content.body = "Your timer has completed."
            content.sound = .default
            
            let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            
            do {
                try await UNUserNotificationCenter.current().add(request)
            } catch {
                print("Failed to send notification: \(error)")
            }
        } else {
            // Fallback for debug mode - use NSSound
            // NSSound.beep()
            NSSound(named: "Sosumi")?.play()
            print("🔔 Timer Finished!")
        }
        
        // Update menu bar
        statusItem?.button?.title = "⏰ Done!"
        
        // Reset after 3 seconds
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000) // 3 seconds
            await MainActor.run {
                self.statusItem?.button?.title = "⏰ Timer"
                self.resetTimer()
            }
        }
    }
    
    func updateDisplay() {
        let timeString = formatDuration(timeRemaining)
        statusItem?.button?.title = timeRemaining > 0 ? " \(timeString)" : "⏰ Timer"
    }
    
    func updateTimerDisplayInMenu() {
        // Update the first menu item (timer display)
        timeLabel?.stringValue = formatTime(timeRemaining)
        // if let menu = statusItem?.menu,
        //    let firstItem = menu.items.first {
        //     firstItem.title = formatTime(timeRemaining)
        // }
    }

    func updateStartPauseButtonIcon() {
        if isRunning {
            // Pause icon
            if let pauseImage = NSImage(systemSymbolName: "pause.fill", accessibilityDescription: "Pause") {
                startPauseButton?.image = pauseImage
            }
            startPauseButton?.toolTip = "Pause Timer"
        } else {
            // Play icon
            if let playImage = NSImage(systemSymbolName: "play.fill", accessibilityDescription: "Start") {
                startPauseButton?.image = playImage
            }
            startPauseButton?.toolTip = "Start Timer"
        }
    }
    
    func updateUI() {
        updateStartPauseButtonIcon()
        timerSlider?.isEnabled = !isRunning
        
        // Update slider to match current time remaining if not running
        if !isRunning {
            timerSlider?.doubleValue = timeRemaining
            selectedDuration = timeRemaining
            timeLabel?.stringValue = formatTime(selectedDuration)
        }
    }
    
    func formatTime(_ time: TimeInterval) -> String {
        let hours = Int(time) / 3600
        let minutes = Int(time) % 3600 / 60
        let seconds = Int(time) % 60
        
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%02d:%02d", minutes, seconds)
        }
    }
    
    func formatDuration(_ duration: TimeInterval) -> String {
        let totalMinutes = Int(duration) / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        
        if hours > 0 {
            if minutes > 0 {
                return "\(hours)h \(minutes)m"
            } else {
                return "\(hours)h"
            }
        } else {
            return "\(minutes)m"
        }
    }
    
    func requestNotificationPermission() async {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            if !granted {
                print("Notification permission denied")
            }
        } catch {
            print("Notification permission error: \(error)")
        }
    }
    
    @objc func quit() {
        NSApplication.shared.terminate(nil)
    }
}

// Create and run the app
let app = NSApplication.shared
let delegate = TimerApp()
app.delegate = delegate
app.setActivationPolicy(.accessory) // Hide from dock
app.run()