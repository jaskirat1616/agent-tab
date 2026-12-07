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
    }

    private static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Agent Tab/Events", isDirectory: true)

    static func latest(at now: Date) -> AgentStatus? {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles])) ?? []
        let newest = files.compactMap { file -> (URL, Date)? in
            guard file.pathExtension == "json",
                  let attributes = try? file.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                  let date = attributes.contentModificationDate,
                  let size = attributes.fileSize, size < 4096 else { return nil }
            if now.timeIntervalSince(date) >= 900 {
                let name = file.deletingPathExtension().lastPathComponent.split(separator: "-")
                guard name.count == 3, name[0] == "run", let pid = Int32(name[1]), pid > 1,
                      kill(pid, 0) == 0 else { return nil }
            }
            return (file, date)
        }.sorted { $0.1 > $1.1 }
        let decoder = JSONDecoder()

        for (file, _) in newest {
            guard let data = try? Data(contentsOf: file),
                  let record = try? decoder.decode(Record.self, from: data) else { continue }
            let elapsed = now.timeIntervalSince(record.updatedAt)
            if record.phase == .complete || record.phase == .failed {
                guard elapsed < 2.8 else { continue }
            } else if let pid = record.ownerPID {
                guard pid > 1, kill(pid, 0) == 0 else { continue }
            } else {
                guard elapsed < 900 else { continue }
            }
            return .init(record.phase, title: record.title, caption: record.caption)
        }
        return nil
    }

    static func command(_ arguments: [String]) -> Int32 {
        let environment = ProcessInfo.processInfo.environment
        let session = environment["AGENT_TAB_SESSION"] ?? "terminal"
        guard !session.isEmpty, session.utf8.count <= 80, session.utf8.allSatisfy({
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }) else {
            return report("Invalid Agent Tab session name.")
        }
        let file = directory.appendingPathComponent(session).appendingPathExtension("json")
        do {
            if arguments == ["clear"] {
                if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
                return 0
            }
            guard (3...4).contains(arguments.count), arguments[0] == "status",
                  let phase = AgentStatus.Phase(rawValue: arguments[1]) else {
                return report("Usage: agent-tab status PHASE TITLE [DETAIL]")
            }
            let title = ActivityText.clean(arguments[2], limit: 120)
            guard !title.isEmpty else { return report("Status needs a title.") }
            let caption = arguments.count == 4 ? ActivityText.clean(arguments[3], limit: 180) : "Terminal"
            let owner = environment["AGENT_TAB_OWNER"].flatMap(Int32.init)
            let record = Record(phase: phase, title: title, caption: caption, updatedAt: .now, ownerPID: owner)

            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                     attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(record).write(to: file, options: .atomic)
            return 0
        } catch {
            return report("Unable to write the Agent Tab status.")
        }
    }

    private static func report(_ message: String) -> Int32 {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        return 2
    }
}
