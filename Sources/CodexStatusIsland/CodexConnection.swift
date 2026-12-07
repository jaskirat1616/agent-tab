import Foundation

@MainActor
final class CodexConnection {
    enum Failure: Error {
        case disconnected
        case rejected
    }

    private struct Pending {
        let resolve: (Result<Data, Error>) -> Void
        let timeout: Task<Void, Never>
    }

    private let connection: UnixWebSocket
    let home: URL
    var didActivateThread: ((String) -> Void)?
    private var pending: [Int: Pending] = [:]
    private var requestID = 0

    init() throws {
        let environment = ProcessInfo.processInfo.environment
        home = environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        let socket = home.appendingPathComponent("app-server-control/app-server-control.sock")
        connection = try UnixWebSocket(path: socket.path)
        connection.onText = { [weak self] data in self?.receive(data) }
        connection.onClose = { [weak self] in self?.disconnectPending() }
    }

    func initialize() async throws {
        let _: Empty = try await request("initialize", parameters: [
            "clientInfo": ["name": "agent_tab", "title": "Agent Tab", "version": "1.0"],
            "capabilities": ["experimentalApi": true]
        ])
        try write(["method": "initialized"])
    }

    func request<Response: Decodable>(_ method: String, parameters: [String: Any]) async throws -> Response {
        let id = requestID
        requestID += 1
        let data: Data = try await withCheckedThrowingContinuation { continuation in
            let timeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                self?.resolve(id, with: .failure(Failure.disconnected))
            }
            pending[id] = Pending(resolve: { continuation.resume(with: $0) }, timeout: timeout)
            do {
                try write(["id": id, "method": method, "params": parameters])
            } catch {
                resolve(id, with: .failure(error))
            }
        }
        return try JSONDecoder().decode(Response.self, from: data)
    }

    func close() {
        connection.close()
    }

    private func write(_ object: [String: Any]) throws {
        try connection.send(JSONSerialization.data(withJSONObject: object))
    }

    private func receive(_ data: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if object["method"] as? String == "thread/status/changed",
           let params = object["params"] as? [String: Any],
           let id = params["threadId"] as? String, let status = params["status"] as? [String: Any],
           status["type"] as? String == "active", (status["activeFlags"] as? [String] ?? []).isEmpty {
            didActivateThread?(id)
        }
        guard let id = object["id"] as? Int, object["method"] == nil else { return }
        if let result = object["result"], let encoded = try? JSONSerialization.data(withJSONObject: result) {
            resolve(id, with: .success(encoded))
        } else {
            resolve(id, with: .failure(Failure.rejected))
        }
    }

    private func resolve(_ id: Int, with result: Result<Data, Error>) {
        guard let request = pending.removeValue(forKey: id) else { return }
        request.timeout.cancel()
        request.resolve(result)
    }

    private func disconnectPending() {
        for id in Array(pending.keys) {
            resolve(id, with: .failure(Failure.disconnected))
        }
    }

    private struct Empty: Decodable {}
}
