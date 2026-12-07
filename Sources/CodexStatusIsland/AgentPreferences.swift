import AgentIslandUI
import ServiceManagement
import SwiftUI

@MainActor @Observable
final class AgentPreferences {
    private let defaults = UserDefaults.standard
    var onChange: (() -> Void)?

    var autoHide: Bool {
        didSet { defaults.set(autoHide, forKey: "AutoHide"); onChange?() }
    }
    var allDisplays: Bool {
        didSet { defaults.set(allDisplays, forKey: "AllDisplays"); onChange?() }
    }
    var hoverDelay: Double {
        didSet { defaults.set(hoverDelay, forKey: "HoverDelay"); onChange?() }
    }
    var previewDuration: Double {
        didSet { defaults.set(previewDuration, forKey: "PreviewDuration"); onChange?() }
    }
    var idleAnimation: IdleAnimation {
        didSet { defaults.set(idleAnimation.rawValue, forKey: "IdleAnimation"); onChange?() }
    }
    private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    private(set) var loginNeedsApproval = SMAppService.mainApp.status == .requiresApproval

    init() {
        autoHide = defaults.object(forKey: "AutoHide") == nil || defaults.bool(forKey: "AutoHide")
        allDisplays = defaults.object(forKey: "AllDisplays") == nil || defaults.bool(forKey: "AllDisplays")
        hoverDelay = defaults.object(forKey: "HoverDelay") as? Double ?? 0.1
        previewDuration = defaults.object(forKey: "PreviewDuration") as? Double ?? 2
        idleAnimation = defaults.string(forKey: "IdleAnimation").flatMap(IdleAnimation.init(rawValue:)) ?? .butterfly
    }

    func setLaunchAtLogin(_ enabled: Bool) throws {
        defer {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            loginNeedsApproval = SMAppService.mainApp.status == .requiresApproval
        }
        if enabled { try SMAppService.mainApp.register() }
        else { try SMAppService.mainApp.unregister() }
    }
}

struct SettingsView: View {
    @Bindable var preferences: AgentPreferences
    @State private var enabled: Set<HookAgent> = []
    @State private var message: String?

    var body: some View {
        TabView {
            displayTab.tabItem { Label("Display", systemImage: "menubar.rectangle") }
            agentsTab.tabItem { Label("Agents", systemImage: "terminal") }
            idleTab.tabItem { Label("Idle", systemImage: "sparkle") }
        }
        .frame(width: 510, height: 391)
        .onAppear(perform: refreshIntegrations)
        .alert("Agent Tab", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    private var displayTab: some View {
        Form {
            Section("Notch") {
                Toggle("Auto-hide when the pointer leaves", isOn: $preferences.autoHide)
                Toggle("Show on all displays", isOn: $preferences.allDisplays)
                Picker("Hover delay", selection: $preferences.hoverDelay) {
                    Text("Instant").tag(0.0)
                    Text("Short").tag(0.1)
                    Text("Deliberate").tag(0.3)
                }
                .disabled(!preferences.autoHide)
                Picker("Activity previews", selection: $preferences.previewDuration) {
                    Text("Off").tag(0.0)
                    Text("1 second").tag(1.0)
                    Text("2 seconds").tag(2.0)
                    Text("4 seconds").tag(4.0)
                }
                .disabled(!preferences.autoHide)
            }
            Section("System") {
                Toggle("Open at login", isOn: Binding(get: { preferences.launchAtLogin || preferences.loginNeedsApproval },
                                                       set: changeLogin))
                if preferences.loginNeedsApproval {
                    Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var agentsTab: some View {
        Form {
            Section("Live activity") {
                LabeledContent("Codex", value: "Local daemon")
                ForEach(HookAgent.allCases) { agent in
                    LabeledContent(agent.label) {
                        Button(enabled.contains(agent) ? "Disable" : "Enable") {
                            do {
                                try AgentHookSettings.setEnabled(!enabled.contains(agent), for: agent)
                                refreshIntegrations()
                            } catch {
                                message = "Could not update \(agent.label). Check access to its configuration file."
                            }
                        }
                    }
                }
                Text("Restart a CLI session after changing its integration.")
                    .foregroundStyle(.secondary)
                    .font(.callout)
            }
            Section("Other terminals") {
                Text("OpenCode, Cursor, Qwen, and other commands can report start and exit through the terminal wrapper.")
                    .foregroundStyle(.secondary)
                    .font(.callout)
                Text("agent-tab run -- command")
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
        .formStyle(.grouped)
    }

    private var idleTab: some View {
        Form {
            Section("When no agent is working") {
                Picker("Animation", selection: $preferences.idleAnimation) {
                    ForEach(IdleAnimation.allCases) { animation in
                        Text(animation.label).tag(animation)
                    }
                }
                if preferences.idleAnimation != .off {
                    IdleArtwork(preferences.idleAnimation)
                        .frame(maxWidth: .infinity, minHeight: 72)
                        .background(.black, in: .rect(cornerRadius: 11))
                }
                Text("Idle animations respect the system Reduce Motion setting.")
                    .foregroundStyle(.secondary)
                    .font(.callout)
            }
        }
        .formStyle(.grouped)
    }

    private func refreshIntegrations() {
        enabled = Set(HookAgent.allCases.filter(AgentHookSettings.isEnabled))
    }

    private func changeLogin(_ value: Bool) {
        do {
            try preferences.setLaunchAtLogin(value)
        } catch {
            message = "Could not change the login item. You can manage it in System Settings."
        }
    }
}
