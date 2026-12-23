import Darwin
import Foundation
import os

/// Talks over a socket file with other processes of this user on this Mac. Nothing here reaches a network.
/// Each message is its length in four bytes, then its content, which is also how Chrome talks to a helper.
@MainActor public final class LocalServer {
    public nonisolated enum Event: Sendable {
        case message(client: Int, Data)
        case closed(client: Int)
    }

    public let events: AsyncStream<Event>
    private let continuation: AsyncStream<Event>.Continuation
    private let listener: Int32
    private let source: any DispatchSourceRead
    private let path: String
    private var lastClient = 0
    /// The lock also keeps a closed descriptor from being written to after macOS has given its number away again.
    private let clients = OSAllocatedUnfairLock(initialState: [Int: Int32]())

    private nonisolated static let largestMessage = 512 * 1024
    private nonisolated static let mostClients = 8

    public init?(at url: URL) {
        path = url.path(percentEncoded: false)
        // A file of an earlier run would be in the way.
        unlink(path)
        guard let listener = Self.makeSocket(path, { Darwin.bind($0, $1, $2) }) else { return nil }
        guard chmod(path, 0o600) == 0, listen(listener, 4) == 0 else {
            close(listener)
            return nil
        }
        self.listener = listener
        (events, continuation) = AsyncStream.makeStream()
        source = DispatchSource.makeReadSource(fileDescriptor: listener, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.accept() } }
        source.setCancelHandler { close(listener) }
        source.resume()
    }

    public func stop() {
        unlink(path)
        source.cancel()
        clients.withLock { for descriptor in $0.values { shutdown(descriptor, SHUT_RDWR) } }
        continuation.finish()
    }

    public func send(_ message: Data, to client: Int) {
        let frame = withUnsafeBytes(of: UInt32(message.count)) { Data($0) } + message
        clients.withLock { clients in
            guard let descriptor = clients[client] else { return }
            let sent = frame.withUnsafeBytes { Darwin.send(descriptor, $0.baseAddress, $0.count, MSG_DONTWAIT) }
            // One that does not read must not hold up the app.
            if sent != frame.count { shutdown(descriptor, SHUT_RDWR) }
        }
    }

    private func accept() {
        let descriptor = Darwin.accept(listener, nil, nil)
        guard descriptor >= 0 else { return }
        var (user, group) = (uid_t(), gid_t())
        let isFull = clients.withLock { $0.count >= Self.mostClients }
        guard !isFull, getpeereid(descriptor, &user, &group) == 0, user == getuid() else {
            close(descriptor)
            return
        }
        Self.ignoreBrokenPipe(descriptor)
        lastClient += 1
        let client = lastClient
        clients.withLock { $0[client] = descriptor }
        Thread.detachNewThread { [clients, continuation] in
            while let message = Self.readMessage(from: descriptor) {
                continuation.yield(.message(client: client, message))
            }
            clients.withLock {
                $0[client] = nil
                close(descriptor)
            }
            continuation.yield(.closed(client: client))
        }
    }

    private nonisolated static func readMessage(from descriptor: Int32) -> Data? {
        guard let header = read(4, from: descriptor) else { return nil }
        let count = Int(header.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
        return count <= largestMessage ? read(count, from: descriptor) : nil
    }

    private nonisolated static func read(_ count: Int, from descriptor: Int32) -> Data? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: min(max(count, 1), 65536))
        while data.count < count {
            let length = Darwin.read(descriptor, &buffer, min(buffer.count, count - data.count))
            if length > 0 {
                data.append(contentsOf: buffer[..<length])
            } else if length == 0 || errno != EINTR {
                return nil
            }
        }
        return data
    }

    // MARK: The helper

    /// Passes everything between the standard input and output of this process and the app, until either side ends.
    public nonisolated static func relay(to url: URL) -> Never {
        guard let app = makeSocket(url.path(percentEncoded: false), { connect($0, $1, $2) }) else { exit(0) }
        signal(SIGPIPE, SIG_IGN)
        Thread.detachNewThread {
            copy(from: STDIN_FILENO, to: app)
            exit(0)
        }
        copy(from: app, to: STDOUT_FILENO)
        exit(0)
    }

    private nonisolated static func copy(from input: Int32, to output: Int32) {
        var buffer = [UInt8](repeating: 0, count: 65536)
        while true {
            let length = Darwin.read(input, &buffer, buffer.count)
            if length < 0, errno == EINTR { continue }
            guard length > 0 else { return }
            var written = 0
            while written < length {
                let count = buffer.withUnsafeBytes { write(output, $0.baseAddress! + written, length - written) }
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { return }
                written += count
            }
        }
    }

    nonisolated static func makeSocket(
        _ path: String, _ attach: (Int32, UnsafePointer<sockaddr>, socklen_t) -> Int32
    ) -> Int32? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        guard path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return nil }
        ignoreBrokenPipe(descriptor)
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                attach(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard result == 0 else {
            close(descriptor)
            return nil
        }
        return descriptor
    }

    private nonisolated static func ignoreBrokenPipe(_ descriptor: Int32) {
        var isOn: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &isOn, socklen_t(MemoryLayout<Int32>.size))
    }
}
