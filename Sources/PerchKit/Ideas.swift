// SPDX-License-Identifier: GPL-3.0-or-later
//
//  What you could ask, for when nothing comes to mind. Every idea is a whole
//  sentence, the same one you'd say, so picking it is the same as saying it.

public struct Idea: Equatable, Sendable {
    public let symbol: String, words: String
    public init(_ symbol: String, _ words: String) { (self.symbol, self.words) = (symbol, words) }
}

/// Ideas that belong together.
public struct Shelf: Equatable, Sendable {
    public let name: String, symbol: String, ideas: [Idea]
    public init(_ name: String, _ symbol: String, _ ideas: [Idea]) { (self.name, self.symbol, self.ideas) = (name, symbol, ideas) }

    public static let all = [
        Shelf("Files", "folder.fill", [
            Idea("desktopcomputer", "Tidy my desktop"), Idea("doc.richtext.fill", "Screenshots to PDF"),
            Idea("arrow.down.circle.fill", "Open my downloads"), Idea("trash.fill", "Empty the trash"),
        ]),
        Shelf("Web", "globe", [
            Idea("text.alignleft", "Sum up this page"), Idea("magnifyingglass", "Google today's news"), Idea("square.on.square.fill", "Compare my open tabs"),
        ]),
        Shelf("Windows", "macwindow.on.rectangle", [
            Idea("rectangle.lefthalf.filled", "Put this left"), Idea("rectangle.righthalf.filled", "Put this right"), Idea("rectangle.inset.filled", "Make this full screen"),
        ]),
        Shelf("Code", "chevron.left.forwardslash.chevron.right", [
            Idea("checklist", "Run my tests"), Idea("clock.fill", "What changed today?"), Idea("hammer.fill", "Is the build green?"), Idea("arrow.up.circle.fill", "Push my branch"),
        ]),
        Shelf("Mac", "laptopcomputer", [
            Idea("camera.viewfinder", "Take a screenshot"), Idea("timer", "Timer for 20 minutes"), Idea("lock.fill", "Lock my Mac"),
        ]),
    ]
    /// What you asked before comes first.
    public static func all(after asked: [String]) -> [Shelf] {
        asked.isEmpty ? all : [Shelf("Again", "clock.arrow.circlepath", asked.map { Idea("clock.arrow.circlepath", $0) })] + all
    }
}

/// Where you are in the ideas: one shelf, one sentence. The notch and the phone move through them the same way.
public struct Browse: Equatable, Sendable {
    public let shelves: [Shelf]
    public private(set) var shelf = 0, idea = 0
    /// Which way the shelves last went.
    public private(set) var way = 1.0
    public init(after asked: [String]) { shelves = Shelf.all(after: asked) }
    public var ideas: [Idea] { shelves[shelf].ideas }
    public var picked: Idea { ideas[idea] }
    /// How far along the shelves, 0 to 1.
    public var along: Double { Double(shelf) / Double(max(shelves.count - 1, 1)) }
    /// One step. False when it went back past the first one, and out.
    public mutating func look(across: Int = 0, down: Int = 0) -> Bool {
        if across < 0 && shelf == 0 || down < 0 && idea == 0 { return false }
        let next = min(max(shelf + across, 0), shelves.count - 1)
        if next != shelf { (way, shelf, idea) = (next > shelf ? 1 : -1, next, 0) } else { idea = min(max(idea + down, 0), ideas.count - 1) }
        return true
    }
}
