import AgentIslandUI
import Foundation

enum AgentPresence: String, Codable {
    case active, idle, finished
}

struct AgentSession: Identifiable, Equatable {
    let id: String
    let agent: String
    let project: String
    let status: AgentStatus
    let presence: AgentPresence
    let updatedAt: Date

    var name: String {
        switch agent.lowercased() {
        case "codex": "Codex"
        case "claude": "Claude"
        case "devin": "Devin"
        case "gemini": "Gemini"
        case "opencode": "OpenCode"
        case "cursor", "cursor-agent": "Cursor"
        case "qwen": "Qwen"
        case "copilot", "github-copilot-cli": "Copilot"
        case "antigravity", "agy": "Antigravity"
        case "cli", "terminal": "CLI"
        default: agent.prefix(1).uppercased() + agent.dropFirst()
        }
    }

    var location: String {
        project.isEmpty ? name : project
    }

    var isWaiting: Bool { presence == .active && status.phase == .waiting }

    static func precedes(_ left: Self, _ right: Self) -> Bool {
        let ranks: [AgentPresence: Int] = [.active: 0, .finished: 1, .idle: 2]
        if left.isWaiting != right.isWaiting { return left.isWaiting }
        if left.presence != right.presence {
            return (ranks[left.presence] ?? 0) < (ranks[right.presence] ?? 0)
        }
        if left.updatedAt != right.updatedAt { return left.updatedAt > right.updatedAt }
        return left.id < right.id
    }

    static func projectName(_ path: String?) -> String {
        guard let path, !path.isEmpty else { return "" }
        let url = URL(fileURLWithPath: path).standardizedFileURL
        if url.path == FileManager.default.homeDirectoryForCurrentUser.path { return "Home" }
        return ActivityText.clean(url.lastPathComponent, limit: 64)
    }
}
