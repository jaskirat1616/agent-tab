import AgentIslandUI
import Foundation
import SQLite3

@MainActor
final class CodexMonitor {
    var didUpdate: ((AgentStatus?) -> Void)?
    private var loop: Task<Void, Never>?
    private var activeThread: String?
    private var recentActivation: String?
    private var activeTurn: String?
    private var caption = "Codex CLI"
    private var lastStatus: AgentStatus?
    private var finishTime: Date?
    private static let ready = AgentStatus(.complete, title: "Ready", caption: "Codex CLI")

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
            activeThread = nil
            recentActivation = nil
            activeTurn = nil
            finishTime = nil
            publish(nil)
        }
        do {
            let rpc = try CodexConnection()
            defer { rpc.close() }
            rpc.didActivateThread = { [weak self] id in self?.recentActivation = id }
            try await rpc.initialize()
            publish(Self.ready)
            var nextScan = Date.distantPast

            while !Task.isCancelled {
                if Date() >= nextScan {
                    let threads: Page<ThreadSummary> = try await rpc.request("thread/list", parameters: [
                        "limit": 24, "sortKey": "updated_at", "sortDirection": "desc",
                        "sourceKinds": ["cli", "exec", "vscode"],
                        "modelProviders": [], "useStateDbOnly": true
                    ])
                    let candidates = threads.data.filter { $0.status.type == "active" }
                    let current = candidates.first { $0.id == activeThread }
                    let newlyActive = candidates.first { $0.id == recentActivation && $0.isCLI(home: rpc.home) }

                    if let selected = newlyActive, selected.id != activeThread {
                        begin(selected.id)
                        try await refresh(selected, on: rpc)
                    } else if let current {
                        try await refresh(current, on: rpc)
                    } else if let thread = activeThread {
                        let turns = try await listTurns(rpc, thread: thread)
                        activeThread = nil
                        activeTurn = nil
                        if recentActivation == thread { recentActivation = nil }
                        finishTime = Date().addingTimeInterval(1.65)
                        switch turns.data.first?.status {
                        case "failed": publish(.init(.failed, title: "Turn failed", caption: caption))
                        case "interrupted": publish(.init(.complete, title: "Interrupted", caption: caption))
                        case "completed": publish(.init(.complete, title: "Done", caption: caption))
                        default: publish(Self.ready)
                        }
                    } else if finishTime == nil, let selected = candidates.first(where: { $0.isCLI(home: rpc.home) }) {
                        begin(selected.id)
                        try await refresh(selected, on: rpc)
                    }
                    nextScan = Date().addingTimeInterval(activeThread == nil ? 0.85 : 0.22)
                }

                if let end = finishTime, Date() >= end {
                    finishTime = nil
                    publish(Self.ready)
                }
                try await Task.sleep(for: .milliseconds(90))
            }
        } catch {
            if CommandLine.arguments.contains("--trace-status") {
                print("Status connection retry: \(error)")
                fflush(nil)
            }
        }
    }

    private func begin(_ thread: String) {
        activeThread = thread
        activeTurn = nil
        caption = "Codex CLI"
        finishTime = nil
        publish(.init(.thinking, title: "Thinking", caption: caption))
    }

    private func refresh(_ thread: ThreadSummary, on rpc: CodexConnection) async throws {
        let flags = thread.status.activeFlags ?? []
        if flags.contains("waitingOnApproval") || flags.contains("waitingOnUserInput") {
            let title = flags.contains("waitingOnApproval") ? "Waiting for approval" : "Waiting for input"
            publish(.init(.waiting, title: title, caption: caption))
        } else {
            try await refreshTurn(rpc, thread: thread.id)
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
            publish(.init(.thinking, title: "Thinking", caption: caption))
            return
        }
        if activeTurn != turn.id {
            activeTurn = turn.id
            caption = "Codex CLI"
        }

        let page: Page<TurnItemEntry>
        do {
            page = try await rpc.request("thread/items/list", parameters: [
                "threadId": thread, "turnId": turn.id, "limit": 8, "sortDirection": "desc"
            ])
        } catch CodexConnection.Failure.rejected {
            publish(.init(.thinking, title: "Thinking", caption: caption))
            return
        }

        let work = page.data.filter { $0.item.type != "agentMessage" }
        let activity = work.first(where: { $0.active && $0.activity != nil })?.activity
            ?? work.first(where: { $0.isBriefActivity && $0.activity != nil })?.activity
            ?? page.data.first(where: { $0.item.type != "userMessage" && $0.item.type != "hookPrompt" })
                .flatMap { $0.isBriefActivity ? $0.activity : nil }

        if let activity {
            if activity.phase != .responding { caption = activity.caption }
            publish(activity)
        } else {
            publish(.init(.thinking, title: "Thinking", caption: caption))
        }
    }

    private func publish(_ value: AgentStatus?) {
        guard value != lastStatus else { return }
        lastStatus = value
        didUpdate?(value)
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
