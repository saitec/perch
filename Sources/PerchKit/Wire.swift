// SPDX-License-Identifier: GPL-3.0-or-later
//
//  What the phone and the Mac say to each other.

import Foundation

/// What a job left lying around.
public struct Mess: Codable, Equatable, Sendable {
    public var windows: Int, files: Int
    /// The files just went to the Trash and can come back.
    public var undo: Bool
    public init(windows: Int = 0, files: Int = 0, undo: Bool = false) { (self.windows, self.files, self.undo) = (windows, files, undo) }
}
public enum Tidy: String, Codable, Sendable { case windows, files, undo }

/// One thing somebody asked, and how it went.
public struct Turn: Codable, Equatable, Identifiable, Sendable {
    public enum State: String, Codable, Sendable { case working, done, failed, stopped }
    public var id: UUID
    public var ask: String
    /// What it's doing right now, in a few words.
    public var step: String?
    public var answer: String
    public var state: State
    public var fromPhone: Bool
    /// What it made, as paths on the Mac.
    public var files: [String] = []
    /// What it did so far, as symbols.
    public var trail: [String] = []
    /// Nil when there's nothing to tidy up.
    public var mess: Mess?
    public init(id: UUID = UUID(), ask: String, step: String? = nil, answer: String = "", state: State = .working, fromPhone: Bool = false, files: [String] = [], trail: [String] = [], mess: Mess? = nil) {
        (self.id, self.ask, self.step, self.answer, self.state, self.fromPhone, self.files, self.trail, self.mess) = (id, ask, step, answer, state, fromPhone, files, trail, mess)
    }
}

/// Something waiting for a yes or a no. It shows on the Mac and on every phone, and the first answer wins.
public struct Card: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var title: String
    /// Exactly what will run.
    public var detail: String
    /// Who wants it: "Claude", or the folder a Claude Code session works in.
    public var from: String
    public var offersAlways: Bool
    public init(id: UUID = UUID(), title: String, detail: String, from: String, offersAlways: Bool = false) {
        (self.id, self.title, self.detail, self.from, self.offersAlways) = (id, title, detail, from, offersAlways)
    }
}
public enum Reply: String, Codable, Sendable { case yes, always, no }

public struct Playing: Codable, Equatable, Sendable {
    public var title: String, artist: String, app: String, isPlaying: Bool
    public init(title: String, artist: String, app: String, isPlaying: Bool) {
        (self.title, self.artist, self.app, self.isPlaying) = (title, artist, app, isPlaying)
    }
}

public struct MacState: Codable, Equatable, Sendable {
    public var name = "Mac"
    /// Nil on a Mac without one.
    public var battery: Int?
    public var charging = false
    public var volume = 0.5
    public var muted = false
    /// Nil when this Mac's screen doesn't let anybody change it.
    public var brightness: Double?
    public var dark = true
    public var awake = false
    public var playing: Playing?
    public var turns: [Turn] = []
    public var cards: [Card] = []
    public var apps: [String] = []
    public var timerEnds: Date?
    /// Without these the trackpad and the screen can't work, and the phone says so.
    public var canTouch = false
    public var canSee = false
    /// What the Mac hears right now. Only for an ESP32, which has no ears of its own here.
    public var hearing: String?
    public init() {}
}

public enum Touch: Codable, Equatable, Sendable {
    /// Points on the Mac's screen, from a finger that slides.
    case move(dx: Double, dy: Double)
    case scroll(dx: Double, dy: Double)
    /// A place on the picture, 0 to 1 each way.
    case go(x: Double, y: Double)
    case click(right: Bool, count: Int)
    case hold(Bool)
}

public enum FromPhone: Codable, Sendable {
    case hello(name: String)
    /// The new key is safely stored; the one in the picture can go.
    case kept
    case ask(String), stop(UUID), fresh
    /// An ESP32's button went down or up. The Mac's own microphone does the listening.
    case listen(Bool)
    case tidy(UUID, Tidy)
    case act(Action)
    case reply(card: UUID, Reply)
    case touch(Touch)
    case type(String)
    case press(key: String, with: [String])
    /// Start or stop sending the screen, and how wide the phone can show it.
    case watch(width: Int?)
    /// The last picture arrived. The next one waits for this, so a slow network never piles up.
    case seen
}

public enum FromMac: Codable, Sendable {
    /// The key to use from now on. Only sent the first time, over a line that is already sealed.
    case welcome(key: Data)
    case state(MacState)
    case trouble(String)
}

/// The first byte tells what follows, so pictures travel as they are.
public enum Parcel: Sendable {
    case words(Data), screen(Data)
    public var data: Data {
        switch self {
        case .words(let body): Data([0]) + body
        case .screen(let body): Data([1]) + body
        }
    }
    public init?(_ data: Data) {
        guard let kind = data.first else { return nil }
        let body = Data(data.dropFirst())
        switch kind {
        case 0: self = .words(body)
        case 1: self = .screen(body)
        default: return nil
        }
    }
}

public extension Card {
    /// More than this fits on no small screen, so a small device never gets to say yes to it.
    static let small = 400
    var isSmall: Bool { title.count + detail.count <= Self.small && !detail.contains("…") && !title.contains("…") }
}
