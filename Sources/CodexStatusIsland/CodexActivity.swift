import AgentIslandUI
import Foundation

struct TurnItemEntry: Decodable {
    struct Item: Decodable {
        struct Action: Decodable {
            let type: String
            let name: String?
            let path: String?
            let command: String?
        }

        struct Change: Decodable {
            struct Kind: Decodable { let type: String }
            let path: String
            let kind: Kind
        }

        let type: String
        let status: String?
        let phase: String?
        let command: String?
        let commandActions: [Action]?
        let changes: [Change]?
        let tool: String?
        let server: String?
        let action: WebAction?
        let path: String?
        let exitCode: Int?

        struct WebAction: Decodable {
            let type: String
            let url: String?
        }
    }

    let item: Item
    let completedAtMs: Int64?

    var active: Bool { item.status == "inProgress" }
    var isBriefActivity: Bool {
        guard let completedAtMs else { return item.type == "agentMessage" }
        return Date().timeIntervalSince1970 - Double(completedAtMs) / 1000 < 1.15
    }

    var activity: AgentStatus? {
        let actions = item.commandActions ?? []
        switch item.type {
        case "commandExecution":
            return commandActivity(actions)
        case "fileChange":
            let changes = item.changes ?? []
            let title: String
            switch changes.first?.kind.type {
            case "add" where changes.count == 1: title = "Creating file"
            case "delete" where changes.count == 1: title = "Removing file"
            default: title = changes.count == 1 ? "Editing file" : "Editing files"
            }
            let detail = changes.count > 1 ? "\(changes.count) files" : fileLabel(changes.first?.path)
            return .init(.writing, title: title, caption: detail ?? "Workspace")
        case "plan":
            return .init(.planning, title: "Planning", caption: "Organizing the next steps")
        case "webSearch":
            switch item.action?.type {
            case "openPage":
                return .init(.networking, title: "Opening page", caption: webHost ?? "Web")
            case "findInPage":
                return .init(.networking, title: "Finding on page", caption: webHost ?? "Web")
            default:
                return .init(.networking, title: "Searching the web", caption: "Web search")
            }
        case "mcpToolCall", "dynamicToolCall":
            let parts = [item.server, item.tool].compactMap { $0 }.map { ActivityText.clean($0) }
            let detail = parts.filter { !$0.isEmpty }.joined(separator: " · ")
            let failed = ["failed", "declined"].contains(item.status ?? "")
            return .init(failed ? .failed : .running, title: failed ? "Tool failed" : "Using a tool",
                         caption: detail.isEmpty ? "Codex CLI" : detail)
        case "collabAgentToolCall", "collabToolCall", "subAgentActivity":
            let title: String
            switch item.tool {
            case "spawnAgent", "spawn_agent": title = "Starting an agent"
            case "wait": title = "Waiting for agents"
            default: title = "Coordinating agents"
            }
            return .init(.agents, title: title, caption: "Subagents")
        case "imageView":
            return .init(.reading, title: "Viewing image", caption: fileLabel(item.path) ?? "Image viewer")
        case "imageGeneration":
            return .init(.writing, title: "Generating image", caption: "Image generation")
        case "enteredReviewMode":
            return .init(.testing, title: "Reviewing changes", caption: "Code review")
        case "exitedReviewMode":
            return .init(.complete, title: "Review complete", caption: "Code review")
        case "contextCompaction":
            return .init(.planning, title: "Compacting context", caption: "Conversation history")
        case "agentMessage":
            return .init(.responding, title: item.phase == "commentary" ? "Sharing progress" : "Responding",
                         caption: "Codex CLI")
        default:
            return nil
        }
    }

    private var webHost: String? {
        item.action?.url.flatMap { URLComponents(string: $0)?.host }.map { ActivityText.clean($0) }
    }

    private func commandActivity(_ actions: [Item.Action]) -> AgentStatus {
        let commands = actions.compactMap(\.command)
        let words = Self.commandWords(commands.first ?? item.command ?? "")
        let command = words.first ?? ""
        let details = command.isEmpty ? "Shell" : command
        if let exitCode = item.exitCode, exitCode != 0 {
            return .init(.failed, title: "Command failed", caption: "\(details) · exit \(exitCode)")
        }

        if let category = Self.commandCategory(words) {
            return .init(category.0, title: category.1, caption: details)
        }
        if let reading = actions.first(where: { $0.type == "read" }),
           let file = fileLabel(reading.name ?? reading.path) {
            let count = actions.filter { $0.type == "read" }.count
            return .init(.reading, title: count > 1 ? "Reading files" : "Reading file",
                         caption: count > 1 ? "\(count) files" : file)
        }
        if let search = actions.first(where: { $0.type == "search" }) {
            return .init(.reading, title: "Searching files", caption: fileLabel(search.path) ?? "Workspace")
        }
        if let list = actions.first(where: { $0.type == "listFiles" }) {
            return .init(.reading, title: "Browsing files", caption: fileLabel(list.path) ?? "Workspace")
        }
        return .init(.running, title: "Running command", caption: details)
    }

    private static func commandWords(_ command: String) -> [String] {
        var words = command.split(whereSeparator: \.isWhitespace).prefix(12).map {
            $0.trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
        }
        if words.count >= 3, ["bash", "zsh", "sh", "fish"].contains(basename(words[0])),
           words[1].hasPrefix("-"), words[1].contains("c") {
            words.removeFirst(2)
        }
        while let first = words.first {
            if ["env", "command", "time", "exec"].contains(basename(first)) {
                words.removeFirst()
            } else if first.contains("="), !first.contains("/") {
                words.removeFirst()
            } else {
                break
            }
        }
        if let first = words.first {
            let name = basename(first)
            words[0] = String(name.prefix { $0.isLetter || $0.isNumber || "._+-".contains($0) }.prefix(32))
        }
        return words
    }

    private static func basename(_ path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? ""
    }

    private static func commandCategory(_ words: [String]) -> (AgentStatus.Phase, String)? {
        guard let tool = words.first, !tool.isEmpty else { return nil }
        let arguments = words.dropFirst()
        let task = arguments.first == "run" ? arguments.dropFirst().first : arguments.first
        let isTest = task == "test" || task?.hasPrefix("test:") == true

        switch tool {
        case "git":
            switch task {
            case "diff": return (.testing, "Checking diff")
            case "add": return (.running, "Staging changes")
            case "commit": return (.running, "Creating commit")
            case "push": return (.networking, "Pushing branch")
            case "fetch", "pull", "clone": return (.networking, "Syncing Git")
            default: return (.reading, "Checking Git")
            }
        case "pytest", "rspec", "vitest", "jest":
            return (.testing, "Running tests")
        case "eslint", "ruff", "swiftlint", "shellcheck":
            return (.testing, "Checking code")
        case "prettier", "swiftformat", "gofmt":
            return (.writing, "Formatting code")
        case "curl", "wget":
            return (.networking, "Fetching data")
        case "npm", "pnpm", "yarn", "bun", "swift", "cargo", "go", "xcodebuild", "make", "gradle", "mvn", "uv", "pip", "pip3", "brew":
            if isTest || arguments.contains("test") { return (.testing, "Running tests") }
            if ["lint", "check", "typecheck", "clippy"].contains(task ?? "") { return (.testing, "Checking code") }
            if ["format", "fmt"].contains(task ?? "") { return (.writing, "Formatting code") }
            if ["install", "ci", "sync", "add"].contains(task ?? "") { return (.networking, "Installing dependencies") }
            if ["build", "compile", "assemble"].contains(task ?? "") || tool == "xcodebuild" {
                return (.running, "Building")
            }
        default:
            if tool.hasPrefix("python"), arguments.first == "-m", arguments.dropFirst().first == "pytest" {
                return (.testing, "Running tests")
            }
        }
        return nil
    }
}

private func fileLabel(_ path: String?) -> String? {
    guard let path else { return nil }
    let label = ActivityText.clean(URL(fileURLWithPath: path).lastPathComponent, limit: 120)
    return label.isEmpty ? nil : label
}

enum ActivityText {
    static func clean(_ text: String, limit: Int = 100) -> String {
        String(text.filter { character in
            !character.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
        }.prefix(limit)).trimmingCharacters(in: .whitespaces)
    }
}
