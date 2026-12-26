// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Everything Perch can do to a Mac by itself. The island, the phone, the
//  command line and Claude all go through this one list.

import CoreGraphics
import Foundation

public enum Level: Codable, Equatable, Sendable {
    /// Both run from 0 to 1.
    case to(Double), by(Double)

    public func from(_ now: Double) -> Double {
        switch self {
        case .to(let value): min(max(value, 0), 1)
        case .by(let step): min(max(now + step, 0), 1)
        }
    }
}

public enum Spot: String, Codable, CaseIterable, Sendable {
    case left, right, top, bottom, full, center, topLeft, topRight, bottomLeft, bottomRight, leftThird, middleThird, rightThird

    /// Where the window goes, as a part of the free screen. The origin is the top left.
    public var part: CGRect {
        let third = 1.0 / 3
        return switch self {
        case .left: CGRect(x: 0, y: 0, width: 0.5, height: 1)
        case .right: CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        case .top: CGRect(x: 0, y: 0, width: 1, height: 0.5)
        case .bottom: CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
        case .full: CGRect(x: 0, y: 0, width: 1, height: 1)
        case .center: CGRect(x: 0.15, y: 0.1, width: 0.7, height: 0.8)
        case .topLeft: CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        case .topRight: CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        case .bottomLeft: CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)
        case .bottomRight: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .leftThird: CGRect(x: 0, y: 0, width: third, height: 1)
        case .middleThird: CGRect(x: third, y: 0, width: third, height: 1)
        case .rightThird: CGRect(x: 2 * third, y: 0, width: third, height: 1)
        }
    }

    public var words: String {
        switch self {
        case .full: "full screen"
        case .center: "in the middle"
        case .topLeft: "top left"
        case .topRight: "top right"
        case .bottomLeft: "bottom left"
        case .bottomRight: "bottom right"
        case .leftThird: "on the left third"
        case .middleThird: "on the middle third"
        case .rightThird: "on the right third"
        default: "on the \(rawValue)"
        }
    }
}

public enum Display: String, Codable, Sendable {
    /// The Mac's own screen, and the biggest one that isn't.
    case laptop, big
}

public struct Placement: Codable, Equatable, Sendable {
    /// Nil is the window in front.
    public var app: String?
    public var spot: Spot
    public var display: Display?
    public init(app: String?, spot: Spot, display: Display? = nil) { (self.app, self.spot, self.display) = (app, spot, display) }
}

public enum Action: Codable, Equatable, Sendable {
    /// An app, a web address or a file.
    case open(String)
    case quit(String), hide(String)
    case place([Placement])
    case volume(Level), brightness(Level)
    /// Nil flips it.
    case mute(Bool?), dark(Bool?), awake(Bool?)
    case playPause, play, pause, next, previous
    case lock, sleep, screenOff, screenshot, showDesktop, emptyTrash
    case search(String)
    case timer(seconds: Double), stopTimer

    /// Can't be taken back, so somebody has to say yes first.
    public var needsYes: Bool { self == .emptyTrash }
}

public enum Query: Codable, Equatable, Sendable { case time, date, battery, playing }

/// A sentence Perch understands without any AI.
public enum Instant: Equatable, Sendable {
    case act([Action])
    case answer(String)
    case ask(Query)
}
