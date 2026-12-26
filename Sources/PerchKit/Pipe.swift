// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Two ways to carry bytes between a phone and the Mac: straight over the
//  network, or through the meeting place on the web (Web/relay.js). What
//  travels is sealed before it gets here, so neither has to be trusted.

import Foundation
import Network

@MainActor
public protocol Pipe: AnyObject {
    var opened: () -> Void { get set }
    var got: (Data) -> Void { get set }
    /// The other side is gone. True when it closed the door on purpose.
    var over: (Bool) -> Void { get set }
    func start()
    func send(_ data: Data)
    func close()
}

/// Straight there.
@MainActor
public final class Cable: Pipe {
    public var opened: () -> Void = {}, got: (Data) -> Void = { _ in }, over: (Bool) -> Void = { _ in }
    private let line: NWConnection
    private var isClosed = false, isOpen = false
    public init(_ line: NWConnection) { self.line = line }

    public func start() {
        line.stateUpdateHandler = { [weak self] state in MainActor.assumeIsolated { self?.changed(state) } }
        line.start(queue: .main)
    }
    private func changed(_ state: NWConnection.State) {
        switch state {
        case .ready: if !isOpen { isOpen = true; opened(); read() }
        case .failed, .cancelled: end(false)
        default: break
        }
    }
    private func read() {
        line.receive(minimumIncompleteLength: 1, maximumLength: 256 << 10) { [weak self] data, _, isOver, error in
            MainActor.assumeIsolated {
                guard let self, !self.isClosed else { return }
                if let data { self.got(data) }
                if isOver || error != nil { self.end(true) } else if !self.isClosed { self.read() }
            }
        }
    }
    private func end(_ onPurpose: Bool) { guard !isClosed else { return }; close(); over(onPurpose) }
    public func send(_ data: Data) {
        guard !isClosed else { return }
        line.send(content: data, completion: .contentProcessed { [weak self] error in if error != nil { MainActor.assumeIsolated { self?.end(false) } } })
    }
    public func close() { isClosed = true; line.cancel() }
}

/// Through the meeting place.
@MainActor
public final class Socket: Pipe {
    public var opened: () -> Void = {}, got: (Data) -> Void = { _ in }, over: (Bool) -> Void = { _ in }
    private let task: URLSessionWebSocketTask
    private var isClosed = false, pulse: Task<Void, Never>?

    /// Only the Mac gives a secret. It proves whose room it is.
    public init(_ room: URL, secret: String? = nil) {
        var request = URLRequest(url: room)
        if let secret { request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization") }
        task = URLSession.shared.webSocketTask(with: request)
        task.maximumMessageSize = 16 << 20
    }
    public func start() {
        task.resume()
        opened()
        pulse = Task { [weak self] in
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(25)); guard let self, !Task.isCancelled else { return }; try? await task.send(.string("ping")) }
        }
        Task { [weak self, task] in
            while true {
                do {
                    let message = try await task.receive()
                    guard let self, !isClosed else { return }
                    if case .data(let data) = message { got(data) }
                } catch {
                    guard let self, !isClosed else { return }
                    close()
                    return over(task.closeCode.rawValue == 1000)
                }
            }
        }
    }
    public func send(_ data: Data) { if !isClosed { task.send(.data(data)) { _ in } } }
    public func close() { isClosed = true; pulse?.cancel(); task.cancel(with: .normalClosure, reason: nil) }

    /// The room's address on a site.
    public static func room(_ name: String, at site: String) -> URL? { URL(string: site.replacing("http", with: "ws", maxReplacements: 1) + "/room/" + name) }
}
