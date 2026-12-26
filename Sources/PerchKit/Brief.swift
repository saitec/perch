// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Never more than four words at a time. Everything longer waits behind a tap.

import Foundation

public extension String {
    private var pieces: [Substring] { split(whereSeparator: \.isWhitespace) }
    var isBrief: Bool { pieces.count <= 4 && count <= 34 }
    func words(_ count: Int = 4) -> String { pieces.prefix(count).joined(separator: " ") }
    /// While you talk: the newest words.
    var newest: String { pieces.suffix(4).joined(separator: " ") }
}

public extension Turn {
    private var opening: String {
        let line = answer.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? ""
        return line.filter { !"*`#".contains($0) }.trimmingCharacters(in: CharacterSet(charactersIn: " .:"))
    }
    /// The result in at most four words.
    var headline: String {
        if state == .stopped { return "Stopped" }
        if !opening.isEmpty, opening.isBrief { return opening }
        return state == .failed ? "Didn't work" : "Done"
    }
    /// The rest of it, for whoever wants to read. Nil when the headline says it all.
    var more: String? {
        let rest = opening.isBrief ? answer.split(separator: "\n", maxSplits: 1).dropFirst().joined() : answer
        let clean = rest.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? nil : clean
    }
}

public extension Card {
    var headline: String { title.isBrief ? title : "Go ahead?" }
    /// Everything behind the headline, never cut.
    var whole: String { title.isBrief ? detail : [title, detail].filter { !$0.isEmpty }.joined(separator: "\n\n") }
}
