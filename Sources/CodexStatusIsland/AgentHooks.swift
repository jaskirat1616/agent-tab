import AgentIslandUI
import CryptoKit
import Darwin
import Foundation

enum HookAgent: String, CaseIterable, Identifiable {
    case claude, devin, gemini

    var id: String { rawValue }
    var label: String {
        switch self {
        case .claude: "Claude Code"
        case .devin: "Devin"
        case .gemini: "Gemini CLI"
        }
    }

    var events: [String] {
        switch self {
        case .claude, .devin:
            ["SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest", "Stop"]
        case .gemini:
            ["SessionStart", "SessionEnd", "BeforeAgent", "BeforeTool", "AfterTool", "Notification", "AfterAgent"]
        }
    }

    var config: URL {
        let env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser
        switch self {
        case .claude:
            let root = env["CLAUDE_CONFIG_DIR"].map { URL(fileURLWithPath: $0) }
                ?? home.appendingPathComponent(".claude")
            return root.appendingPathComponent("settings.json")
        case .devin:
            let root = env["XDG_CONFIG_HOME"].map { URL(fileURLWithPath: $0) }
                ?? home.appendingPathComponent(".config")
            return root.appendingPathComponent("devin/config.json")
        case .gemini:
            return home.appendingPathComponent(".gemini/settings.json")
        }
    }
}

enum AgentHookSettings {
    private typealias Object = [String: Any]

    static func isEnabled(_ agent: HookAgent) -> Bool {
        guard let document = try? read(agent.config), let hooks = document["hooks"] as? Object else { return false }
        return agent.events.allSatisfy { event in
            let groups = hooks[event] as? [Object] ?? []
            return groups.contains { group in
                (group["hooks"] as? [Object])?.contains { owns($0, agent: agent, event: event) } ?? false
            }
        }
    }

    static func setEnabled(_ enabled: Bool, for agent: HookAgent) throws {
        let config = agent.config.resolvingSymlinksInPath()
        let original = try read(config)
        var document = original
        guard original["hooks"] == nil || original["hooks"] is Object else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var hooks = original["hooks"] as? Object ?? [:]
        var changed = false

        for event in agent.events {
            guard hooks[event] == nil || hooks[event] is [Object] else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let old = hooks[event] as? [Object] ?? []
            var hasOurs = false
            var groups: [Object] = old.compactMap { group in
                guard let commands = group["hooks"] as? [Object] else { return group }
                let found = commands.contains { owns($0, agent: agent, event: event) }
                hasOurs = hasOurs || found
                guard found, !enabled else { return group }
                changed = true
                let keep = commands.filter { !owns($0, agent: agent, event: event) }
                guard !keep.isEmpty else { return nil }
                var value = group
                value["hooks"] = keep
                return value
            }
            if enabled && !hasOurs {
                var command: Object = ["type": "command", "command": hookCommand(agent, event),
                                       "timeout": agent == .gemini ? 2500 : 3]
                if agent == .gemini { command["name"] = "agent-tab-\(event.lowercased())" }
                groups.append(["matcher": "", "hooks": [command]])
                changed = true
            }
            hooks[event] = groups.isEmpty ? nil : groups
        }

        guard changed else { return }
        document["hooks"] = hooks.isEmpty ? nil : hooks
        let bytes = try JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try write(bytes + Data([10]), to: config)
    }

    static func command(_ arguments: [String]) -> Int32 {
        guard arguments.count == 2, let agent = HookAgent(rawValue: arguments[1]) else {
            return describe("Usage: agent-tab integration enable|disable|status claude|devin|gemini", code: 2)
        }
        do {
            switch arguments[0] {
            case "enable": try setEnabled(true, for: agent)
            case "disable": try setEnabled(false, for: agent)
            case "status": return describe(isEnabled(agent) ? "Enabled" : "Off", code: 0)
            default: return describe("Unknown integration command.", code: 2)
            }
            return describe("\(agent.label): \(isEnabled(agent) ? "enabled" : "off")", code: 0)
        } catch {
            return describe("Could not update \(agent.label) settings. Check the config file format and access.", code: 1)
        }
    }

    private static func hookCommand(_ agent: HookAgent, _ event: String) -> String {
        "\"$HOME/.local/bin/agent-tab\" hook \(agent.rawValue) \(event)"
    }

    private static func owns(_ handler: Object, agent: HookAgent, event: String) -> Bool {
        handler["command"] as? String == hookCommand(agent, event)
    }

    private static func read(_ url: URL) throws -> Object {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        let data = try Data(contentsOf: url)
        guard let result = try JSONSerialization.jsonObject(with: data) as? Object else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return result
    }

    private static func write(_ data: Data, to url: URL) throws {
        let files = FileManager.default
        let folder = url.deletingLastPathComponent()
        try files.createDirectory(at: folder, withIntermediateDirectories: true,
                                  attributes: [.posixPermissions: 0o700])
        let existed = files.fileExists(atPath: url.path)
        let mode = existed ? (try files.attributesOfItem(atPath: url.path))[.posixPermissions] : nil
        if existed {
            let backup = url.appendingPathExtension("before-agent-tab")
            if !files.fileExists(atPath: backup.path) { try files.copyItem(at: url, to: backup) }
        }
        let staging = folder.appendingPathComponent(".agent-tab-\(UUID().uuidString)")
        guard files.createFile(atPath: staging.path, contents: data, attributes: [.posixPermissions: mode ?? 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        defer { try? files.removeItem(at: staging) }
        guard rename(staging.path, url.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    private static func describe(_ line: String, code: Int32) -> Int32 {
        (code == 0 ? FileHandle.standardOutput : FileHandle.standardError).write(Data((line + "\n").utf8))
        return code
    }
}

enum AgentHookReporter {
    static func report(_ arguments: [String]) -> Int32 {
        guard arguments.count == 2, let agent = HookAgent(rawValue: arguments[0]) else { return 0 }
        defer {
            if agent == .gemini { FileHandle.standardOutput.write(Data("{}\n".utf8)) }
        }
        let env = ProcessInfo.processInfo.environment
        let data = FileHandle.standardInput.readDataToEndOfFile()
        guard env["AGENT_TAB_TRACKING"] != "0", data.count <= 2_097_152,
              let event = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rawID = event["session_id"] as? String, !rawID.isEmpty else { return 0 }

        // Devin imports Claude hooks by default. Its own config supplies the same events.
        if agent == .claude && (env["DEVIN_PROJECT_DIR"] != nil || event["prompt_id"] != nil) { return 0 }

        let name = agent.rawValue
        let owned = env["AGENT_TAB_AGENT"] == name && env["AGENT_TAB_OWNER"] != nil
        let hash = SHA256.hash(data: Data(rawID.utf8)).prefix(14).map { String(format: "%02x", $0) }.joined()
        let id = (owned ? env["AGENT_TAB_SESSION"] : nil) ?? "hook-\(name)-\(hash)"
        let owner = owned ? env["AGENT_TAB_OWNER"].flatMap(Int32.init) : nil
        let cwdProject = AgentSession.projectName(event["cwd"] as? String)
        let envProject = owned ? (env["AGENT_TAB_PROJECT"] ?? "") : ""
        let devinRoot = agent == .devin ? AgentSession.projectName(env["DEVIN_PROJECT_DIR"]) : ""
        let project = !cwdProject.isEmpty ? cwdProject : (!envProject.isEmpty ? envProject : devinRoot)
        let hook = arguments[1]
        if hook == "SessionEnd" {
            try? AgentActivityStore.clear(id: id)
            return 0
        }

        let status: AgentStatus
        let presence: AgentPresence
        let tool = event["tool_name"] as? String ?? ""
        let toolInput = event["tool_input"] as? [String: Any]
        switch hook {
        case "SessionStart", "Stop", "AfterAgent":
            status = .init(.complete, title: "Ready", caption: "")
            presence = .idle
        case "UserPromptSubmit", "BeforeAgent", "PostToolUse", "AfterTool":
            status = .init(.thinking, title: "Thinking", caption: "")
            presence = .active
        case "PermissionRequest":
            status = .init(.waiting, title: "Waiting for approval", caption: ActivityText.clean(tool, limit: 44))
            presence = .active
        case "Notification":
            guard event["notification_type"] as? String == "ToolPermission" else { return 0 }
            status = .init(.waiting, title: "Waiting for approval", caption: ActivityText.clean(tool, limit: 44))
            presence = .active
        case "PreToolUse", "BeforeTool":
            status = toolStatus(tool, input: toolInput)
            presence = .active
        default: return 0
        }
        try? AgentActivityStore.save(id: id, agent: name, project: project.isEmpty ? env["AGENT_TAB_PROJECT"] ?? "" : project,
                                     owner: owner, status: status, presence: presence)
        return 0
    }

    private static func toolStatus(_ tool: String, input: [String: Any]?) -> AgentStatus {
        let type = tool.lowercased()
        switch type {
        case "read", "read_file", "read_many_files", "notebook_read", "read_page_content":
            return .init(.reading, title: "Reading files", caption: "")
        case "grep", "glob", "glob_search", "grep_search", "list_directory", "search_file_content", "find_file_by_name":
            return .init(.reading, title: "Searching files", caption: "")
        case "write", "edit", "multi_edit", "multiedit", "write_file", "replace", "apply_patch", "notebook_edit":
            return .init(.writing, title: "Editing files", caption: "")
        case "bash", "exec", "shell", "run_shell_command", "write_to_process", "get_output", "kill_shell":
            if let command = input?["command"] as? String, let classified = classifyShellCommand(command) {
                return classified
            }
            return .init(.running, title: "Running command", caption: "")
        case "websearch", "web_search", "webfetch", "web_fetch", "google_web_search":
            return .init(.networking, title: "Looking up information", caption: "")
        case "agent", "task", "run_subagent", "read_subagent":
            return .init(.agents, title: "Working with subagents", caption: "")
        case "todowrite", "todo_write", "write_todos", "enterplanmode", "skill":
            return .init(.planning, title: "Planning", caption: "")
        case "askuserquestion", "ask_user_question", "exit_plan_mode", "exitplanmode":
            return .init(.waiting, title: "Waiting for input", caption: "")
        case "request_scope", "add_workspace_directory":
            return .init(.waiting, title: "Waiting for approval", caption: "")
        default:
            if type.hasPrefix("mcp__") || type.hasPrefix("mcp_") {
                return .init(.networking, title: "Using MCP tool", caption: "")
            }
            return .init(.running, title: "Using a tool", caption: ActivityText.clean(tool, limit: 44))
        }
    }

    private static func classifyShellCommand(_ command: String) -> AgentStatus? {
        var words = command.split(whereSeparator: \.isWhitespace).prefix(8).map {
            String($0).trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
        }
        while let first = words.first, ["env", "command", "time", "exec"].contains(first) || (first.contains("=") && !first.contains("/")) {
            words.removeFirst()
        }
        guard let rawTool = words.first else { return nil }
        let tool = rawTool.split(separator: "/").last.map(String.init) ?? rawTool
        let args = words.dropFirst()
        let task = args.first == "run" ? args.dropFirst().first : args.first
        let isTest = task == "test" || task?.hasPrefix("test:") == true

        switch tool {
        case "git":
            switch task {
            case "diff": return .init(.testing, title: "Checking diff", caption: "")
            case "commit": return .init(.running, title: "Creating commit", caption: "")
            case "push": return .init(.networking, title: "Pushing branch", caption: "")
            case "fetch", "pull", "clone": return .init(.networking, title: "Syncing Git", caption: "")
            default: return .init(.reading, title: "Checking Git", caption: "")
            }
        case "pytest", "rspec", "vitest", "jest":
            return .init(.testing, title: "Running tests", caption: "")
        case "eslint", "ruff", "swiftlint", "shellcheck":
            return .init(.testing, title: "Checking code", caption: "")
        case "prettier", "swiftformat", "gofmt":
            return .init(.writing, title: "Formatting code", caption: "")
        case "curl", "wget":
            return .init(.networking, title: "Fetching data", caption: "")
        case "npm", "pnpm", "yarn", "bun", "swift", "cargo", "go", "xcodebuild", "make", "gradle", "mvn", "uv", "pip", "pip3", "brew":
            if isTest || args.contains("test") { return .init(.testing, title: "Running tests", caption: "") }
            if ["lint", "check", "typecheck", "clippy"].contains(task ?? "") { return .init(.testing, title: "Checking code", caption: "") }
            if ["format", "fmt"].contains(task ?? "") { return .init(.writing, title: "Formatting code", caption: "") }
            if ["install", "ci", "sync", "add"].contains(task ?? "") { return .init(.networking, title: "Installing dependencies", caption: "") }
            if ["build", "compile", "assemble"].contains(task ?? "") || tool == "xcodebuild" {
                return .init(.running, title: "Building", caption: "")
            }
        default:
            if tool.hasPrefix("python"), args.first == "-m", args.dropFirst().first == "pytest" {
                return .init(.testing, title: "Running tests", caption: "")
            }
        }
        return nil
    }
}
