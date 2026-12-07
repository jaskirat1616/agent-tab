import CryptoKit
import Darwin
import Foundation

/// The local Codex daemon carries WebSocket JSON-RPC on a private Unix socket.
@MainActor
final class UnixWebSocket {
    enum Failure: Error {
        case socketUnavailable
        case invalidMessage
    }

    var onText: ((Data) -> Void)?
    var onClose: (() -> Void)?

    private let handle: FileHandle
    private let expectedAccept: String
    private var reader: Task<Void, Never>?
    private var buffer = Data()
    private var fragment: Data?
    private var queued: [Data] = []
    private var upgraded = false
    private var closed = false
    private static let messageLimit = 16 * 1024 * 1024

    init(path: String) throws {
        var address = sockaddr_un()
        let pathBytes = Array(path.utf8CString)
        guard pathBytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw Failure.socketUnavailable }
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: pathBytes.map { UInt8(bitPattern: $0) }) }

        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw Failure.socketUnavailable }
        var enabled: Int32 = 1
        guard fcntl(fd, F_SETFD, FD_CLOEXEC) == 0,
              setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout<Int32>.size)) == 0 else {
            Darwin.close(fd)
            throw Failure.socketUnavailable
        }
        let addressLength = socklen_t(address.sun_len)
        let result = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, addressLength)
            }
        }
        guard result == 0 else {
            Darwin.close(fd)
            throw Failure.socketUnavailable
        }

        handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        let key = Data((0..<16).map { _ in UInt8.random(in: 0...255) }).base64EncodedString()
        let proof = Data((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").utf8)
        expectedAccept = Data(Insecure.SHA1.hash(data: proof)).base64EncodedString()
        let headers = [
            "GET / HTTP/1.1", "Host: localhost", "Upgrade: websocket", "Connection: Upgrade",
            "Sec-WebSocket-Key: \(key)", "Sec-WebSocket-Version: 13", "", ""
        ]
        try handle.write(contentsOf: Data(headers.joined(separator: "\r\n").utf8))

        let (messages, continuation) = AsyncStream<Data>.makeStream()
        handle.readabilityHandler = { file in
            let bytes = file.availableData
            if bytes.isEmpty {
                file.readabilityHandler = nil
                continuation.finish()
            } else {
                continuation.yield(bytes)
            }
        }
        reader = Task { [weak self] in
            for await bytes in messages {
                guard let self else { return }
                do { try consume(bytes) } catch { close(); return }
            }
            self?.close()
        }
    }

    func send(_ data: Data) throws {
        guard !closed else { throw Failure.socketUnavailable }
        if upgraded {
            try sendFrame(opcode: 1, payload: data)
        } else {
            queued.append(data)
        }
    }

    func close() {
        guard !closed else { return }
        closed = true
        reader?.cancel()
        handle.readabilityHandler = nil
        try? handle.close()
        onClose?()
    }

    private func consume(_ data: Data) throws {
        buffer.append(data)
        if !upgraded {
            guard let terminator = buffer.range(of: Data("\r\n\r\n".utf8)) else {
                if buffer.count > 8192 { throw Failure.invalidMessage }
                return
            }
            let headers = String(decoding: buffer[..<terminator.lowerBound], as: UTF8.self)
                .components(separatedBy: "\r\n")
            guard headers.first?.hasPrefix("HTTP/1.1 101 ") == true,
                  headers.contains(where: { header in
                      let fields = header.split(separator: ":", maxSplits: 1)
                      return fields.count == 2 && fields[0].lowercased() == "sec-websocket-accept"
                          && fields[1].trimmingCharacters(in: .whitespaces) == expectedAccept
                  }) else { throw Failure.invalidMessage }
            buffer = Data(buffer[terminator.upperBound...])
            upgraded = true
            for message in queued { try sendFrame(opcode: 1, payload: message) }
            queued.removeAll()
        }

        while let frame = try readFrame() {
            switch frame.opcode {
            case 0:
                guard var previous = fragment else { throw Failure.invalidMessage }
                previous.append(frame.payload)
                guard previous.count <= Self.messageLimit else { throw Failure.invalidMessage }
                fragment = frame.final ? nil : previous
                if frame.final { onText?(previous) }
            case 1:
                if frame.final { onText?(frame.payload) } else { fragment = frame.payload }
            case 8:
                try sendFrame(opcode: 8, payload: frame.payload)
                close()
                return
            case 9:
                try sendFrame(opcode: 10, payload: frame.payload)
            default:
                break
            }
        }
    }

    private func readFrame() throws -> (opcode: UInt8, final: Bool, payload: Data)? {
        guard buffer.count >= 2 else { return nil }
        let flags = buffer[0]
        let size = buffer[1]
        guard size & 0x80 == 0, flags & 0x70 == 0 else { throw Failure.invalidMessage }
        let small = Int(size)
        let extra = small < 126 ? 0 : (small == 126 ? 2 : 8)
        let header = 2 + extra
        guard buffer.count >= header else { return nil }
        let count = extra == 0 ? UInt64(small) : buffer[2..<header].reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        guard count <= Self.messageLimit else { throw Failure.invalidMessage }
        let end = header + Int(count)
        guard buffer.count >= end else { return nil }
        let payload = Data(buffer[header..<end])
        buffer = Data(buffer[end...])
        return (flags & 0x0F, flags & 0x80 != 0, payload)
    }

    private func sendFrame(opcode: UInt8, payload: Data) throws {
        guard payload.count <= 65535 else { throw Failure.invalidMessage }
        var frame = Data([0x80 | opcode])
        if payload.count < 126 {
            frame.append(0x80 | UInt8(payload.count))
        } else {
            frame.append(0xFE)
            frame.append(UInt8(payload.count >> 8))
            frame.append(UInt8(payload.count & 0xFF))
        }
        let mask = (0..<4).map { _ in UInt8.random(in: 0...255) }
        frame.append(contentsOf: mask)
        frame.append(contentsOf: payload.enumerated().map { index, byte in byte ^ mask[index % mask.count] })
        try handle.write(contentsOf: frame)
    }
}
