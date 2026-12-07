import AgentIslandUI
import Darwin
import Foundation

enum AgentActivityStore {
    private struct Record: Codable {
        let phase: AgentStatus.Phase
        let title: String
        let caption: String
        let updatedAt: Date
        let ownerPID: Int32?
        let agent: String?
        let project: String?
        let presence: AgentPresence?
    }

    private static var directory: URL {
        if let path = ProcessInfo.processInfo.environment["AGENT_TAB_EVENTS_DIR"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Agent Tab/Events", isDirectory: true)
    }

    static func sessions(at now: Date) -> [AgentSession] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles])) ?? []
        let decoder = JSONDecoder()
        return files.compactMap { file in
            guard file.pathExtension == "json",
                  let attributes = try? file.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]),
                  attributes.isRegularFile == true, let changed = attributes.contentModificationDate,
                  let size = attributes.fileSize, size < 4096 else { return nil }
            let id = file.deletingPathExtension().lastPathComponent
            if now.timeIntervalSince(changed) > 900 {
                let parts = id.split(separator: "-")
                guard parts.count >= 3, parts[0] == "run", let pid = Int32(parts[1]), isAlive(pid) else { return nil }
            }
            guard let data = try? Data(contentsOf: file),
                  let record = try? decoder.decode(Record.self, from: data) else { return nil }
            let phase = record.phase
            let presence = record.presence ?? (phase == .complete || phase == .failed ? .finished : .active)
            switch presence {
            case .finished:
                guard now.timeIntervalSince(record.updatedAt) < 3.2 else { return nil }
            case .active, .idle:
                if let pid = record.ownerPID {
                    guard isAlive(pid) else { return nil }
                } else if now.timeIntervalSince(record.updatedAt) >= 900 {
                    return nil
                }
            }
            return AgentSession(
                id: "report:\(id)", agent: record.agent ?? "cli", project: record.project ?? "",
                status: .init(phase, title: record.title, caption: record.caption),
                presence: presence, updatedAt: record.updatedAt
            )
        }.sorted(by: AgentSession.precedes)
    }

    static func command(_ arguments: [String]) -> Int32 {
        let environment = ProcessInfo.processInfo.environment
        let id = environment["AGENT_TAB_SESSION"] ?? "terminal"
        guard valid(id) else { return report("Invalid Agent Tab session name.") }
        do {
            if arguments == ["clear"] {
                try clear(id: id)
                return 0
            }
            let idle = arguments.first == "idle"
            let phase: AgentStatus.Phase
            let title: String
            let caption: String
            if idle && (1...2).contains(arguments.count) {
                phase = .complete
                title = "Ready"
                caption = arguments.count == 2 ? arguments[1] : ""
            } else if (3...4).contains(arguments.count), arguments[0] == "status",
                      let value = AgentStatus.Phase(rawValue: arguments[1]) {
                phase = value
                title = arguments[2]
                caption = arguments.count == 4 ? arguments[3] : ""
            } else {
                return report("Usage: agent-tab status PHASE TITLE [DETAIL] or agent-tab idle [DETAIL]")
            }
            guard !ActivityText.clean(title).isEmpty else { return report("Status needs a title.") }
            try save(id: id, agent: environment["AGENT_TAB_AGENT"] ?? "cli",
                     project: environment["AGENT_TAB_PROJECT"] ?? "",
                     owner: environment["AGENT_TAB_OWNER"].flatMap(Int32.init),
                     status: .init(phase, title: title, caption: caption),
                     presence: idle ? .idle : (phase == .complete || phase == .failed ? .finished : .active))
            return 0
        } catch {
            return report("Unable to write the Agent Tab status.")
        }
    }

    static func save(id: String, agent: String, project: String, owner: Int32?,
                     status: AgentStatus, presence: AgentPresence) throws {
        guard valid(id) else { throw CocoaError(.fileWriteInvalidFileName) }
        let record = Record(phase: status.phase,
                            title: ActivityText.clean(status.title, limit: 120),
                            caption: ActivityText.clean(status.caption, limit: 180),
                            updatedAt: .now, ownerPID: owner,
                            agent: ActivityText.clean(agent, limit: 32),
                            project: ActivityText.clean(project, limit: 64),
                            presence: presence)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(record).write(to: location(id), options: .atomic)
    }

    static func clear(id: String) throws {
        guard valid(id) else { throw CocoaError(.fileWriteInvalidFileName) }
        let file = location(id)
        do {
            try FileManager.default.removeItem(at: file)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {}
    }

    private static func valid(_ id: String) -> Bool {
        !id.isEmpty && id.utf8.count <= 80 && id.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }
    }

    private static func location(_ id: String) -> URL {
        directory.appendingPathComponent(id).appendingPathExtension("json")
    }

    private static func isAlive(_ pid: Int32) -> Bool {
        pid > 1 && (kill(pid, 0) == 0 || errno == EPERM)
    }

    private static func report(_ message: String) -> Int32 {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        return 2
    }
}
