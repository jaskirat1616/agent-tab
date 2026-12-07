import AgentIslandUI
import Foundation
import SQLite3

@MainActor
final class CodexMonitor {
    var didUpdate: (([AgentSession]) -> Void)?

    private struct Track {
        var project: String
        var status = AgentStatus(.thinking, title: "Thinking", caption: "")
        var presence = AgentPresence.active
        var turn: String?
        var caption = ""
        var updated = Date()
        var lastPoll = Date.distantPast
    }

    private var loop: Task<Void, Never>?
    private var tracks: [String: Track] = [:]
    private var localSources: Set<String> = []
    private var lastSessions: [AgentSession] = []

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await monitorConnection()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func monitorConnection() async {
        defer {
            tracks.removeAll()
            localSources.removeAll()
            publish()
        }
        do {
            let rpc = try CodexConnection()
            defer { rpc.close() }
            try await rpc.initialize()
            while !Task.isCancelled {
                let threads: Page<ThreadSummary> = try await rpc.request("thread/list", parameters: [
                    "limit": 48, "sortKey": "updated_at", "sortDirection": "desc",
                    "sourceKinds": ["cli", "exec", "vscode"], "modelProviders": [], "useStateDbOnly": true
                ])
                try await scan(threads.data, on: rpc)
                publish()
                try await Task.sleep(for: tracks.values.contains(where: { $0.presence == .active })
                                     ? .milliseconds(280) : .milliseconds(700))
            }
        } catch {
            if CommandLine.arguments.contains("--trace-status") {
                print("Status connection retry: \(error)")
                fflush(nil)
            }
        }
    }

    private func scan(_ threads: [ThreadSummary], on rpc: CodexConnection) async throws {
        let now = Date()
        let candidates = threads.filter { thread in
            guard thread.status.type == "active" || tracks[thread.id] != nil else { return false }
            if localSources.contains(thread.id) { return true }
            guard thread.isCLI(home: rpc.home) else { return false }
            localSources.insert(thread.id)
            return true
        }
        let existing = Dictionary(uniqueKeysWithValues: candidates.map { ($0.id, $0.status.type) })

        for thread in candidates where thread.status.type == "active" {
            if tracks[thread.id] == nil {
                tracks[thread.id] = Track(project: AgentSession.projectName(thread.cwd))
            }
        }
        for id in Array(tracks.keys) {
            guard let track = tracks[id], existing[id] != "active" else { continue }
            if track.presence == .active {
                let turns = try await listTurns(rpc, thread: id)
                let outcome = turns.data.first
                if outcome?.id == track.turn || track.turn == nil {
                    switch outcome?.status {
                    case "failed": update(id, .init(.failed, title: "Turn failed", caption: track.caption), .finished)
                    case "interrupted": update(id, .init(.complete, title: "Interrupted", caption: track.caption), .finished)
                    case "completed": update(id, .init(.complete, title: "Done", caption: track.caption), .finished)
                    default: update(id, .init(.complete, title: "Ready", caption: ""), .idle)
                    }
                } else {
                    update(id, .init(.complete, title: "Ready", caption: ""), .idle)
                }
            } else if track.presence == .finished && now.timeIntervalSince(track.updated) < 3.2 {
                continue
            } else if existing[id] == "idle" {
                update(id, .init(.complete, title: "Ready", caption: ""), .idle)
            } else {
                tracks.removeValue(forKey: id)
                localSources.remove(id)
            }
        }

        let active = candidates.filter { $0.status.type == "active" }.sorted {
            (tracks[$0.id]?.lastPoll ?? .distantPast) < (tracks[$1.id]?.lastPoll ?? .distantPast)
        }
        // Rotate through busy sessions so one terminal cannot starve another.
        for thread in active.prefix(6) {
            tracks[thread.id]?.lastPoll = now
            let flags = thread.status.activeFlags ?? []
            if flags.contains("waitingOnApproval") || flags.contains("waitingOnUserInput") {
                let title = flags.contains("waitingOnApproval") ? "Waiting for approval" : "Waiting for input"
                update(thread.id, .init(.waiting, title: title, caption: tracks[thread.id]?.caption ?? ""), .active)
            } else {
                try await refreshTurn(rpc, thread: thread.id)
            }
        }
    }

    private func listTurns(_ rpc: CodexConnection, thread: String) async throws -> Page<TurnSummary> {
        try await rpc.request("thread/turns/list", parameters: [
            "threadId": thread, "limit": 1, "sortDirection": "desc", "itemsView": "notLoaded"
        ])
    }

    private func refreshTurn(_ rpc: CodexConnection, thread: String) async throws {
        let turns = try await listTurns(rpc, thread: thread)
        guard let turn = turns.data.first, turn.status == "inProgress" else {
            update(thread, .init(.thinking, title: "Thinking", caption: ""), .active)
            return
        }
        if tracks[thread]?.turn != turn.id {
            tracks[thread]?.turn = turn.id
            tracks[thread]?.caption = ""
        }

        let page: Page<TurnItemEntry>
        do {
            page = try await rpc.request("thread/items/list", parameters: [
                "threadId": thread, "turnId": turn.id, "limit": 8, "sortDirection": "desc"
            ])
        } catch CodexConnection.Failure.rejected {
            update(thread, .init(.thinking, title: "Thinking", caption: ""), .active)
            return
        }

        let work = page.data.filter { $0.item.type != "agentMessage" }
        let activity = work.first(where: { $0.active && $0.activity != nil })?.activity
            ?? work.first(where: { $0.isBriefActivity && $0.activity != nil })?.activity
            ?? page.data.first(where: { $0.item.type != "userMessage" && $0.item.type != "hookPrompt" })
                .flatMap { $0.isBriefActivity ? $0.activity : nil }
        if let activity {
            if activity.phase != .responding { tracks[thread]?.caption = activity.caption }
            update(thread, activity, .active)
        } else {
            update(thread, .init(.thinking, title: "Thinking", caption: tracks[thread]?.caption ?? ""), .active)
        }
    }

    private func update(_ id: String, _ status: AgentStatus, _ presence: AgentPresence) {
        guard tracks[id]?.status != status || tracks[id]?.presence != presence else { return }
        tracks[id]?.status = status
        tracks[id]?.presence = presence
        tracks[id]?.updated = .now
    }

    private func publish() {
        let sessions = tracks.map { id, track in
            AgentSession(id: "codex:\(id)", agent: "codex", project: track.project, status: track.status,
                         presence: track.presence, updatedAt: track.updated)
        }.sorted(by: AgentSession.precedes)
        guard sessions != lastSessions else { return }
        lastSessions = sessions
        didUpdate?(sessions)
    }
}

private struct Page<Element: Decodable>: Decodable {
    let data: [Element]
}

private struct ThreadSummary: Decodable {
    struct Status: Decodable {
        let type: String
        let activeFlags: [String]?
    }
    let id: String
    let source: String?
    let cwd: String?
    let status: Status

    func isCLI(home: URL) -> Bool {
        if source == "cli" || source == "exec" { return true }
        guard source == "vscode" else { return false }

        // Local daemon sessions can carry the vscode source. Their persisted
        // originator distinguishes a terminal client from the editor extension.
        let database = home.appendingPathComponent("state_5.sqlite")
        var connection: OpaquePointer?
        defer { sqlite3_close(connection) }
        guard sqlite3_open_v2(database.path, &connection, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            return false
        }
        return id.withCString { idPointer in
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            guard sqlite3_prepare_v2(connection, "SELECT originator FROM threads WHERE id = ?1", -1, &statement, nil) == SQLITE_OK else {
                return false
            }
            guard sqlite3_bind_text(statement, 1, idPointer, -1, nil) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_ROW,
                  let originator = sqlite3_column_text(statement, 0) else { return false }
            return String(cString: originator) == "codex-tui"
        }
    }
}

private struct TurnSummary: Decodable {
    let id: String
    let status: String
}
