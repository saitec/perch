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
        Shelf("Mac", "laptopcomputer", [
            Idea("camera.viewfinder", "Take a screenshot"), Idea("timer", "Timer for 20 minutes"), Idea("lock.fill", "Lock my Mac"),
        ]),
    ]
    /// What you asked before comes first.
    public static func all(after asked: [String]) -> [Shelf] {
        asked.isEmpty ? all : [Shelf("Again", "clock.arrow.circlepath", asked.map { Idea("clock.arrow.circlepath", $0) })] + all
    }
}
