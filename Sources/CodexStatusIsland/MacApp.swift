import AgentIslandUI
import AppKit
import SwiftUI

@main
struct MacApp {
    @MainActor
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        switch arguments.first {
        case "--bridge": exit(AgentActivityStore.command(Array(arguments.dropFirst())))
        case "--hook": exit(AgentHookReporter.report(Array(arguments.dropFirst())))
        case "--integration": exit(AgentHookSettings.command(Array(arguments.dropFirst())))
        default: break
        }
        let application = NSApplication.shared
        let delegate = IslandApplication()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
private final class IslandApplication: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let monitor = CodexMonitor()
    private let menuItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let presentation = IslandPresentation()
    private let preferences = AgentPreferences()
    private let menu = NSMenu()
    private let trace = CommandLine.arguments.contains("--trace-status")
    private var displays: [CGDirectDisplayID: DisplayIsland] = [:]
    private var demoWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var poller: Timer?
    private var hidden = false
    private var nextExternalCheck = Date.distantPast
    private var externalSessions: [AgentSession] = []
    private var codexSessions: [AgentSession] = []
    private var sessions: [AgentSession] = []
    private var pinnedID: String?
    private var primaryID: String?
    private var peekUntil = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        let iconURL = Bundle.main.url(forResource: "MenuIcon", withExtension: "png")
        let icon = iconURL.flatMap(NSImage.init(contentsOf:))
            ?? NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Agent Tab")
        icon?.size = NSSize(width: 17, height: 17)
        icon?.isTemplate = true
        menuItem.button?.image = icon
        menuItem.button?.setAccessibilityLabel("Agent Tab")
        menu.delegate = self
        menuItem.menu = menu
        updateMenu()
        syncDisplays()

        preferences.onChange = { [weak self] in
            guard let self else { return }
            peekUntil = .distantPast
            syncDisplays()
            tick()
        }
        monitor.didUpdate = { [weak self] sessions in
            self?.codexSessions = sessions
            self?.refreshStatus()
        }
        monitor.start()
        NotificationCenter.default.addObserver(
            self, selector: #selector(syncDisplays),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        let timer = Timer(timeInterval: 0.10, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        timer.tolerance = 0.02
        RunLoop.main.add(timer, forMode: .common)
        poller = timer
        tick()
        if CommandLine.arguments.contains("--demo") { showDemo() }
        if CommandLine.arguments.contains("--settings") { showSettings() }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        updateMenu()
    }

    private func updateMenu() {
        menu.removeAllItems()
        let current = NSMenuItem(title: presentation.status.title, action: nil, keyEquivalent: "")
        current.isEnabled = false
        menu.addItem(current)
        if !presentation.status.caption.isEmpty {
            let detail = NSMenuItem(title: presentation.status.caption, action: nil, keyEquivalent: "")
            detail.isEnabled = false
            menu.addItem(detail)
        }
        menu.addItem(.separator())
        let picker = NSMenu()
        let automatic = NSMenuItem(title: "Follow activity", action: #selector(selectSession(_:)), keyEquivalent: "")
        automatic.target = self
        automatic.state = pinnedID == nil ? .on : .off
        picker.addItem(automatic)
        if !sessions.isEmpty { picker.addItem(.separator()) }
        for session in sessions {
            let label = session.project.isEmpty ? session.name : "\(session.name) · \(session.project)"
            let item = NSMenuItem(title: "\(label) — \(session.status.title)",
                                  action: #selector(selectSession(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = session.id
            item.state = pinnedID == session.id ? .on : .off
            picker.addItem(item)
        }
        let pickerItem = NSMenuItem(title: "Sessions (\(sessions.count))", action: nil, keyEquivalent: "")
        pickerItem.submenu = picker
        menu.addItem(pickerItem)

        for (title, action, key) in [
            ("Settings…", #selector(showSettings), ","),
            ("Open Demo", #selector(showDemo), "d"),
            ("Auto-hide", #selector(toggleAutoHide), ""),
            (hidden ? "Show Islands" : "Hide Islands", #selector(toggleLive), ""),
            ("Quit Agent Tab", #selector(quit), "q")
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            if action == #selector(toggleAutoHide) { item.state = preferences.autoHide ? .on : .off }
            menu.addItem(item)
        }
    }

    @objc private func selectSession(_ sender: NSMenuItem) {
        pinnedID = sender.representedObject as? String
        refreshStatus()
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 510, height: 391),
                                  styleMask: [.titled, .closable, .miniaturizable],
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.title = "Agent Tab Settings"
            window.contentView = NSHostingView(rootView: SettingsView(preferences: preferences))
            window.center()
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    @objc private func showDemo() {
        if demoWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 430, height: 360),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.title = "Agent Tab Demo"
            window.minSize = NSSize(width: 324, height: 265)
            window.contentView = NSHostingView(rootView: IslandDemo())
            window.center()
            demoWindow = window
        }
        demoWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    @objc private func toggleAutoHide() {
        preferences.autoHide.toggle()
    }

    @objc private func toggleLive() {
        hidden.toggle()
        syncDisplays()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @objc private func syncDisplays() {
        let allScreens = NSScreen.screens
        let primary = allScreens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
        let shownScreens = preferences.allDisplays ? allScreens : primary.map { [$0] } ?? []
        let screens = shownScreens.compactMap { screen -> (CGDirectDisplayID, NSScreen)? in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }
            return (number.uint32Value, screen)
        }
        let connected = Set(screens.map(\.0))
        for id in Array(displays.keys) where !connected.contains(id) {
            displays.removeValue(forKey: id)?.panel.orderOut(nil)
        }
        for (id, screen) in screens {
            let island = displays[id] ?? DisplayIsland(presentation: presentation)
            displays[id] = island
            island.position(on: screen)
            if hidden {
                island.panel.orderOut(nil)
            } else {
                island.panel.orderFrontRegardless()
            }
            if trace {
                let anchor = island.notch.depth > 0 ? "physical notch" : "screen top"
                print("Panel anchor: \(anchor), screen: \(screen.localizedName), top: \(island.panel.frame.maxY)")
                fflush(nil)
            }
        }
    }

    @objc private func tick() {
        let now = Date()
        if now >= nextExternalCheck {
            nextExternalCheck = now.addingTimeInterval(0.30)
            externalSessions = AgentActivityStore.sessions(at: now)
            refreshStatus()
        }
        guard !hidden else { return }
        let location = preferences.autoHide ? NSEvent.mouseLocation : .zero
        for display in displays.values {
            display.updateHover(location, autoHide: preferences.autoHide, hoverDelay: preferences.hoverDelay,
                                extraHeight: presentation.extraHeight, peekUntil: peekUntil, now: now)
        }
    }

    private func refreshStatus() {
        let ordered = (codexSessions + externalSessions).sorted(by: AgentSession.precedes)
        if let pin = pinnedID, !ordered.contains(where: { $0.id == pin }) { pinnedID = nil }
        if ordered != sessions {
            sessions = ordered
            if trace {
                print("Sessions: \(sessions.map { "\($0.name)=\($0.status.title)" }.joined(separator: ", "))")
                fflush(nil)
            }
        }

        let active = ordered.filter { $0.presence == .active }
        let focused = ordered.first { $0.id == pinnedID } ?? ordered.first
        let idle = active.isEmpty && !ordered.contains { $0.presence == .finished }
        let art = idle ? preferences.idleAnimation : .off
        let status = focused?.status ?? IslandPresentation.ready
        let changed = status.title != presentation.status.title || status.phase != presentation.status.phase
            || focused?.id != primaryID
        if changed, !idle, preferences.previewDuration > 0 {
            peekUntil = Date().addingTimeInterval(preferences.previewDuration + (status.phase == .waiting ? 1 : 0))
        }

        let secondary = ordered.filter { $0.id != focused?.id }.map {
            IslandSession(id: $0.id, agent: $0.name, project: $0.project, status: $0.status)
        }
        presentation.status = status
        presentation.source = focused?.name
        presentation.secondary = secondary
        presentation.activeCount = active.count
        presentation.idle = art
        primaryID = focused?.id
        if changed && trace {
            print("\(status.title) | \(status.caption)")
            fflush(nil)
        }
    }
}

@MainActor @Observable
private final class IslandPresentation {
    static let ready = AgentStatus(.complete, title: "Ready", caption: "")
    var status = ready
    var source: String?
    var secondary: [IslandSession] = []
    var activeCount = 0
    var idle: IdleAnimation = .off

    var extraHeight: CGFloat {
        if idle != .off { return 30 }
        guard !secondary.isEmpty else { return 0 }
        return 9 + CGFloat(min(secondary.count, 3)) * 29 + (secondary.count > 3 ? 19 : 0)
    }
}

@MainActor @Observable
private final class DisplayPresentation {
    var notch = AgentIsland.Notch(width: 56, depth: 0)
    var size = CGSize(width: 370, height: 56)
    var mode: AgentIsland.DisplayMode = .compact
}

@MainActor
private final class DisplayIsland {
    let panel: NSPanel
    private let presentation = DisplayPresentation()
    var notch: AgentIsland.Notch { presentation.notch }
    private var hoverEnteredAt: Date?
    private var hoverUntil = Date.distantPast

    init(presentation: IslandPresentation) {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 370, height: 100),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let hosting = NSHostingView(rootView: LiveIsland(presentation: presentation, display: self.presentation))
        hosting.sizingOptions = []
        hosting.frame = NSRect(origin: .zero, size: panel.frame.size)
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
    }

    func position(on screen: NSScreen) {
        let center: CGFloat
        if screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            let width = right.minX - left.maxX
            presentation.notch = .init(width: width, depth: screen.safeAreaInsets.top)
            center = left.maxX + width / 2
        } else {
            presentation.notch = .init(width: 48, depth: 0)
            center = screen.frame.midX
        }

        let top = notch.depth > 0 ? screen.frame.maxY : screen.visibleFrame.maxY
        let width = min((max(300, notch.expandedWidthLimit) / 2).rounded(.up) * 2 + 24, screen.frame.width)
        let height = notch.depth + notch.expandedHeight + 128
        presentation.size = CGSize(width: width, height: height)
        panel.setFrame(NSRect(x: center - width / 2, y: top - height, width: width, height: height),
                       display: true)
        panel.contentView?.frame = NSRect(origin: .zero, size: presentation.size)
    }

    func updateHover(_ point: CGPoint, autoHide: Bool, hoverDelay: Double, extraHeight: CGFloat,
                     peekUntil: Date, now: Date) {
        let frame = panel.frame
        let targetWidth: CGFloat
        let targetHeight: CGFloat
        switch presentation.mode {
        case .compact:
            targetWidth = notch.hoverWidth
            targetHeight = notch.tabHeight + 8
        case .preview:
            targetWidth = min(frame.width, notch.previewWidth + 10)
            targetHeight = notch.depth + notch.previewHeight + 7
        case .expanded:
            targetWidth = frame.width - 10
            targetHeight = notch.depth + notch.expandedHeight + extraHeight + 7
        }
        let target = CGRect(x: frame.midX - targetWidth / 2, y: frame.maxY - targetHeight,
                            width: targetWidth, height: targetHeight + 1)
        if autoHide && target.contains(point) {
            if hoverEnteredAt == nil { hoverEnteredAt = now }
            if let entered = hoverEnteredAt, now.timeIntervalSince(entered) >= hoverDelay {
                hoverUntil = now.addingTimeInterval(0.32)
            }
        } else {
            hoverEnteredAt = nil
        }

        let mode: AgentIsland.DisplayMode
        if !autoHide || now < hoverUntil {
            mode = .expanded
        } else if now < peekUntil {
            mode = .preview
        } else {
            mode = .compact
        }
        if mode != presentation.mode { presentation.mode = mode }
    }
}

private struct LiveIsland: View {
    var presentation: IslandPresentation
    var display: DisplayPresentation

    var body: some View {
        AgentIsland(status: presentation.status, notch: display.notch,
                    mode: display.mode, source: presentation.source,
                    sessions: presentation.secondary, activeCount: presentation.activeCount,
                    idleAnimation: presentation.idle)
            .frame(width: display.size.width, height: display.size.height, alignment: .top)
    }
}
