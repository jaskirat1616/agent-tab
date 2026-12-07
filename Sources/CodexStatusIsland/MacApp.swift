import AgentIslandUI
import AppKit
import SwiftUI

@main
struct MacApp {
    @MainActor
    static func main() {
        if CommandLine.arguments.dropFirst().first == "--bridge" {
            exit(AgentActivityStore.command(Array(CommandLine.arguments.dropFirst(2))))
        }
        let application = NSApplication.shared
        let delegate = IslandApplication()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
private final class IslandApplication: NSObject, NSApplicationDelegate {
    private let monitor = CodexMonitor()
    private let menuItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let presentation = IslandPresentation()
    private let trace = CommandLine.arguments.contains("--trace-status")
    private var displays: [CGDirectDisplayID: DisplayIsland] = [:]
    private var demoWindow: NSWindow?
    private var poller: Timer?
    private var hidden = false
    private var autoHide = UserDefaults.standard.object(forKey: "AutoHide") as? Bool ?? true
    private var nextExternalCheck = Date.distantPast
    private var externalStatus: AgentStatus?
    private var codexStatus: AgentStatus?
    private var peekUntil = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        let iconURL = Bundle.main.url(forResource: "MenuIcon", withExtension: "png")
        let icon = iconURL.flatMap(NSImage.init(contentsOf:))
            ?? NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Agent Tab")
        icon?.size = NSSize(width: 17, height: 17)
        icon?.isTemplate = true
        menuItem.button?.image = icon
        menuItem.button?.setAccessibilityLabel("Agent Tab")
        updateMenu()
        syncDisplays()

        monitor.didUpdate = { [weak self] status in
            self?.codexStatus = status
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
    }

    private func updateMenu() {
        let menu = NSMenu()
        let current = NSMenuItem(title: presentation.status.title, action: nil, keyEquivalent: "")
        current.isEnabled = false
        menu.addItem(current)
        if !presentation.status.caption.isEmpty {
            let detail = NSMenuItem(title: presentation.status.caption, action: nil, keyEquivalent: "")
            detail.isEnabled = false
            menu.addItem(detail)
        }
        menu.addItem(.separator())

        for (title, action, key) in [
            ("Open Demo", #selector(showDemo), "d"),
            ("Auto-hide", #selector(toggleAutoHide), ""),
            (hidden ? "Show Islands" : "Hide Islands", #selector(toggleLive), ""),
            ("Quit Agent Tab", #selector(quit), "q")
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            if action == #selector(toggleAutoHide) { item.state = autoHide ? .on : .off }
            menu.addItem(item)
        }
        menuItem.menu = menu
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
        autoHide.toggle()
        UserDefaults.standard.set(autoHide, forKey: "AutoHide")
        peekUntil = .distantPast
        updateMenu()
        tick()
    }

    @objc private func toggleLive() {
        hidden.toggle()
        updateMenu()
        syncDisplays()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @objc private func syncDisplays() {
        let screens = NSScreen.screens.compactMap { screen -> (CGDirectDisplayID, NSScreen)? in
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
            externalStatus = AgentActivityStore.latest(at: now)
            refreshStatus()
        }
        guard !hidden else { return }
        let location = autoHide ? NSEvent.mouseLocation : .zero
        for display in displays.values {
            display.updateHover(location, autoHide: autoHide, peekUntil: peekUntil, now: now)
        }
    }

    private func refreshStatus() {
        let next = externalStatus ?? codexStatus ?? IslandPresentation.ready
        let source: String? = externalStatus != nil ? "CLI" : (codexStatus != nil ? "Codex" : nil)
        guard next != presentation.status || source != presentation.source else { return }
        if next.title != presentation.status.title || next.phase != presentation.status.phase {
            peekUntil = Date().addingTimeInterval(next.phase == .waiting ? 3.5 : 2.0)
        }
        presentation.status = next
        presentation.source = source
        updateMenu()
        if trace {
            print("\(next.title) | \(next.caption)")
            fflush(nil)
        }
    }
}

@MainActor @Observable
private final class IslandPresentation {
    static let ready = AgentStatus(.complete, title: "Ready", caption: "Agent Tab")
    var status = ready
    var source: String?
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
        let width = min(((notch.expandedWidthLimit + 24) / 2).rounded(.up) * 2, screen.frame.width)
        let height = notch.attachmentInset + notch.expandedHeight + 12
        presentation.size = CGSize(width: width, height: height)
        panel.setFrame(NSRect(x: center - width / 2, y: top - height, width: width, height: height),
                       display: true)
        panel.contentView?.frame = NSRect(origin: .zero, size: presentation.size)
    }

    func updateHover(_ point: CGPoint, autoHide: Bool, peekUntil: Date, now: Date) {
        let frame = panel.frame
        let targetWidth: CGFloat
        let targetHeight: CGFloat
        switch presentation.mode {
        case .compact:
            targetWidth = notch.hoverWidth
            targetHeight = notch.tabHeight + 8
        case .preview:
            targetWidth = min(frame.width, notch.previewWidth + 10)
            targetHeight = notch.attachmentInset + notch.previewHeight + 7
        case .expanded:
            targetWidth = frame.width - 10
            targetHeight = notch.attachmentInset + notch.expandedHeight + 7
        }
        let target = CGRect(x: frame.midX - targetWidth / 2, y: frame.maxY - targetHeight,
                            width: targetWidth, height: targetHeight + 1)
        if autoHide && target.contains(point) {
            if hoverEnteredAt == nil { hoverEnteredAt = now }
            if let entered = hoverEnteredAt, now.timeIntervalSince(entered) >= 0.10 {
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
                    mode: display.mode, source: presentation.source)
            .frame(width: display.size.width, height: display.size.height, alignment: .top)
    }
}
