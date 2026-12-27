// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The private line between a phone and the Mac.
//
//  Both already share a key from the code the phone scanned. Each side makes
//  a throwaway key pair for this one connection, proves it knows the shared
//  key, and both work out the same two session keys: one per direction. Every
//  message is then sealed with AES-GCM and a number that only goes up, so
//  nothing can be read, changed, replayed or put in another order. Because
//  the throwaway keys are thrown away, a key stolen later opens nothing that
//  was recorded earlier. Here it's Apple's CryptoKit. Web/public/line.js does
//  the same with the browser's own.

import CommonCrypto
import CryptoKit
import Foundation

public enum Trouble: Error, Equatable { case refused, broken, tooBig }

public struct Hello: Codable, Sendable {
    public var device: String
    public var key: Data
    public var proof: Data
}

public enum Handshake {
    static let phoneSide = Data("perch 2 phone".utf8), macSide = Data("perch 2 mac".utf8)

    static func proof(_ shared: SymmetricKey, _ parts: [Data]) -> Data {
        var hash = HMAC<SHA256>(key: shared)
        // Lengths first, so no two different lists of parts can look the same.
        for part in parts { withUnsafeBytes(of: UInt32(part.count).bigEndian) { hash.update(data: Data($0)) }; hash.update(data: part) }
        return Data(hash.finalize())
    }

    static func line(_ mine: Curve25519.KeyAgreement.PrivateKey, _ theirs: Data, _ shared: SymmetricKey, phone: Data, mac: Data, isMac: Bool) throws -> Line {
        let secret = try mine.sharedSecretFromKeyAgreement(with: .init(rawRepresentation: theirs))
        func key(_ side: Data) -> SymmetricKey {
            secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: shared.withUnsafeBytes { Data($0) }, sharedInfo: side + phone + mac, outputByteCount: 32)
        }
        return isMac ? Line(send: key(macSide), receive: key(phoneSide)) : Line(send: key(phoneSide), receive: key(macSide))
    }

    /// The phone's half.
    public struct Phone {
        let mine = Curve25519.KeyAgreement.PrivateKey(), shared: SymmetricKey, device: String
        public init(device: String, key: Data) { (self.device, shared) = (device, SymmetricKey(data: key)) }
        public var hello: Hello {
            let key = mine.publicKey.rawRepresentation
            return Hello(device: device, key: key, proof: Handshake.proof(shared, [Handshake.phoneSide, Data(device.utf8), key]))
        }
        public func finish(_ answer: Hello) throws -> Line {
            let key = mine.publicKey.rawRepresentation
            guard Handshake.proof(shared, [Handshake.macSide, Data(device.utf8), key, answer.key]).same(as: answer.proof) else { throw Trouble.refused }
            return try Handshake.line(mine, answer.key, shared, phone: key, mac: answer.key, isMac: false)
        }
    }

    /// The Mac's half.
    public static func answer(_ hello: Hello, key: Data) throws -> (Hello, Line) {
        let shared = SymmetricKey(data: key)
        guard proof(shared, [phoneSide, Data(hello.device.utf8), hello.key]).same(as: hello.proof) else { throw Trouble.refused }
        let mine = Curve25519.KeyAgreement.PrivateKey(), open = mine.publicKey.rawRepresentation
        let line = try line(mine, hello.key, shared, phone: hello.key, mac: open, isMac: true)
        return (Hello(device: hello.device, key: open, proof: proof(shared, [macSide, Data(hello.device.utf8), hello.key, open])), line)
    }
}

extension Data {
    /// Takes as long for a near miss as for a wild guess.
    func same(as other: Data) -> Bool { count == other.count && zip(self, other).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0 }
}

public struct Line: Sendable {
    let sendKey: SymmetricKey, receiveKey: SymmetricKey
    var sent: UInt64 = 0, received: UInt64 = 0
    init(send: SymmetricKey, receive: SymmetricKey) { (sendKey, receiveKey) = (send, receive) }

    private static func nonce(_ count: UInt64) throws -> AES.GCM.Nonce {
        try AES.GCM.Nonce(data: Data(count: 4) + withUnsafeBytes(of: count.bigEndian) { Data($0) })
    }
    public mutating func seal(_ data: Data) throws -> Data {
        let box = try AES.GCM.seal(data, using: sendKey, nonce: Self.nonce(sent))
        sent += 1
        return Data(box.ciphertext + box.tag)
    }
    public mutating func open(_ data: Data) throws -> Data {
        guard data.count >= 16 else { throw Trouble.broken }
        let box = try AES.GCM.SealedBox(nonce: Self.nonce(received), ciphertext: data.dropLast(16), tag: data.suffix(16))
        guard let clear = try? AES.GCM.open(box, using: receiveKey) else { throw Trouble.broken }
        received += 1
        return clear
    }
}

/// Cuts a stream back into messages. Each starts with its length in four bytes.
public struct Framer: Sendable {
    /// Small until the other side has proved who it is.
    public var limit: Int
    private var buffer = Data()
    public init(limit: Int) { self.limit = limit }

    public static func frame(_ data: Data) -> Data { withUnsafeBytes(of: UInt32(data.count).bigEndian) { Data($0) } + data }

    public mutating func add(_ data: Data) { buffer.append(data) }
    public mutating func next() throws -> Data? {
        guard buffer.count >= 4 else { return nil }
        let size = buffer.prefix(4).reduce(0) { $0 << 8 | Int($1) }
        guard size <= limit else { throw Trouble.tooBig }
        guard buffer.count >= 4 + size else { return nil }
        defer { buffer = Data(buffer.dropFirst(4 + size)) }
        return Data(buffer.dropFirst(4).prefix(size))
    }
}

/// What the square code on the Mac holds.
public struct Invite: Codable, Equatable, Sendable {
    public var device: String, key: Data, mac: String, port: UInt16, hosts: [String]
    /// The web app's address, and this Mac's room there. Without them it's this network only.
    public var site: String?, room: String?
    public static let service = "_perch._tcp", port: UInt16 = 47872

    public init(device: String, key: Data, mac: String, port: UInt16, hosts: [String], site: String? = nil, room: String? = nil) {
        (self.device, self.key, self.mac, self.port, self.hosts, self.site, self.room) = (device, key, mac, port, hosts, site, room)
    }
    public static func fresh(mac: String, port: UInt16, hosts: [String], site: String? = nil, room: String? = nil) -> Invite {
        Invite(device: UUID().uuidString, key: SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }, mac: mac, port: port, hosts: hosts, site: site, room: room)
    }

    /// What a Muse Charm shows, because it can't scan. None looks like another. `typed` in line.js does the same.
    public static let signs = Array("23456789ACEHKLTX")
    /// The twelve signs in what somebody typed, or nil while some are missing.
    public static func code(_ words: String) -> String? {
        let found = words.uppercased().filter { !$0.isWhitespace && $0 != "-" }
        return found.count == 12 && found.allSatisfy(signs.contains) ? found : nil
    }
    /// Slow on purpose, so guessing them all takes far longer than the ten minutes they live.
    public static func typed(_ code: String, mac: String, port: UInt16, hosts: [String], site: String?, room: String) -> Invite? {
        let salt = Array("perch charm \(room)".utf8)
        var made = [UInt8](repeating: 0, count: 48)
        guard CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), code, code.utf8.count, salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512), 400_000, &made, made.count) == Int32(kCCSuccess) else { return nil }
        return Invite(device: NSUUID(uuidBytes: Array(made[32...])).uuidString, key: Data(made[..<32]), mac: mac, port: port, hosts: hosts, site: site, room: room)
    }

    /// A web app's address, cleaned up. Only https, so nobody on the way can change the page
    /// or hear the Mac's secret. This computer itself is the one exception, for the checks.
    public static func site(_ words: String) -> String? {
        guard let link = URL(string: words.trimmingCharacters(in: .whitespacesAndNewlines)), let host = link.host()?.lowercased(), !host.isEmpty, link.user() == nil else { return nil }
        guard link.scheme == "https" || (link.scheme == "http" && ["127.0.0.1", "localhost"].contains(host)) else { return nil }
        return "\(link.scheme!)://\(host)\(link.port.map { ":\($0)" } ?? "")"
    }

    /// With a site, any camera opens the web app and the iPhone app reads the same code.
    /// The key stands behind the #, which browsers never send anywhere.
    public var link: URL {
        var parts = URLComponents()
        parts.queryItems = [.init(name: "d", value: device), .init(name: "k", value: key.base64EncodedString().replacing("+", with: "-").replacing("/", with: "_")),
                            .init(name: "m", value: mac), .init(name: "p", value: "\(port)"), .init(name: "h", value: hosts.joined(separator: ","))]
        if let room { parts.queryItems?.append(.init(name: "r", value: room)) }
        // A plus would come out as a space in a browser.
        let facts = (parts.percentEncodedQuery ?? "").replacing("+", with: "%2B")
        return URL(string: site.map { "\($0)/#\(facts)" } ?? "perch://pair?\(facts)")!
    }
    public init?(link: URL) {
        let isOurs = link.scheme == "perch" && link.host() == "pair", web = Self.site(link.absoluteString)
        guard isOurs || web != nil, let facts = isOurs ? link.query(percentEncoded: true) : link.fragment(percentEncoded: true) else { return nil }
        var parts = URLComponents()
        parts.percentEncodedQuery = facts
        let value = { (name: String) in parts.queryItems?.first { $0.name == name }?.value }
        guard let device = value("d"), UUID(uuidString: device) != nil, let mac = value("m"), let port = value("p").flatMap(UInt16.init),
              let key = value("k").flatMap({ Data(base64Encoded: $0.replacing("-", with: "+").replacing("_", with: "/")) }), key.count == 32 else { return nil }
        let room = value("r").flatMap { $0.count == 64 && $0.allSatisfy(\.isHexDigit) ? $0 : nil }
        let site = room == nil ? nil : web
        self.init(device: device, key: key, mac: mac, port: port, hosts: (value("h") ?? "").split(separator: ",").map(String.init), site: site, room: site == nil ? nil : room)
    }
}
