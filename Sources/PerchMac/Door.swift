// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 MF DEV, Adrian and the Openbar contributors
//
//  From Openbar's ClaudeHookServer.swift and IslandClient.swift, cut down to
//  what Perch needs: the local socket that Claude Code's hooks and the
//  `perch` command talk to. Only this Mac's own user can connect.

import Darwin
import Foundation

final class Door: @unchecked Sendable {
    /// Somebody waiting for an answer. Answering twice does nothing.
    final class Caller: @unchecked Sendable {
        private let descriptor: Int32, lock = NSLock()
        private var isOpen = true
        /// The program on the other end.
        let pid: pid_t
        fileprivate init(_ descriptor: Int32, _ pid: pid_t) { (self.descriptor, self.pid) = (descriptor, pid) }

        /// It stopped waiting, as when the question was answered in the terminal.
        var isGone: Bool { pid > 0 && kill(pid, 0) != 0 && errno == ESRCH }

        func answer(_ data: Data = Data()) {
            lock.withLock {
                guard isOpen else { return }
                isOpen = false
                data.withUnsafeBytes { bytes in
                    guard var from = bytes.baseAddress else { return }
                    var left = bytes.count
                    while left > 0 {
                        let sent = Darwin.write(descriptor, from, left)
                        if sent > 0 { left -= sent; from += sent } else if errno != EINTR { break }
                    }
                }
                close(descriptor)
            }
        }
        deinit { answer() }
    }

    private let path: String, handler: @Sendable ([String: Any], Caller) -> Void
    private let queue = DispatchQueue(label: "perch.door", attributes: .concurrent)
    private var listener: DispatchSourceRead?

    init(path: String, handler: @escaping @Sendable ([String: Any], Caller) -> Void) { (self.path, self.handler) = (path, handler) }

    @discardableResult
    func open() -> Bool {
        let folder = (path as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        unlink(path)
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        var address = sockaddr_un()
        guard descriptor >= 0, path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else { return false }
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: Array(path.utf8)) }
        // Nobody else may connect, from the moment it exists.
        let mask = umask(0o077)
        let bound = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
        umask(mask)
        guard bound == 0, listen(descriptor, 16) == 0 else { Darwin.close(descriptor); return false }
        let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        source.setEventHandler { [weak self] in self?.accept(descriptor) }
        source.setCancelHandler { Darwin.close(descriptor) }
        source.resume()
        listener = source
        return true
    }
    func shut() { listener?.cancel(); listener = nil; unlink(path) }

    private func accept(_ descriptor: Int32) {
        let client = Darwin.accept(descriptor, nil, nil)
        guard client >= 0 else { return }
        var uid: uid_t = 0, gid: gid_t = 0
        guard getpeereid(client, &uid, &gid) == 0, uid == getuid() else { Darwin.close(client); return }
        var on: Int32 = 1, wait = timeval(tv_sec: 5, tv_usec: 0), pid: pid_t = 0, size = socklen_t(MemoryLayout<pid_t>.size)
        setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
        getsockopt(client, SOL_LOCAL, LOCAL_PEERPID, &pid, &size)
        let caller = Caller(client, pid)
        queue.async { [handler] in
            var heard = Data(), piece = [UInt8](repeating: 0, count: 64 << 10)
            while heard.count < 8 << 20 {
                let count = Darwin.read(client, &piece, piece.count)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { break }
                heard.append(contentsOf: piece[0..<count])
                // `nc` keeps its side open while it waits, so the message is over when it reads as whole.
                if piece[count - 1] == 125 || piece[count - 1] == 10, let words = (try? JSONSerialization.jsonObject(with: heard)) as? [String: Any] { return handler(words, caller) }
            }
            if let words = (try? JSONSerialization.jsonObject(with: heard)) as? [String: Any] { handler(words, caller) } else { caller.answer() }
        }
    }
}
