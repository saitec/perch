// SPDX-License-Identifier: GPL-3.0-or-later
//
//  What glasses say to you and send to your Mac, without a single sound in it,
//  so perch-check can try all of it. Glasses.swift gives it a mouth and an ear.

import Foundation
import PerchKit

/// Whose frame it is, and so how you skip a song on it. That's how you talk.
public enum Frame: String, CaseIterable, Sendable {
    case meta = "Meta", google = "Google"
    public var skip: String { self == .google ? "Swipe forward" : "Tap twice" }
}

public struct Whisper {
    public enum Act: Equatable {
        /// Said aloud. With a card, it's that whole question.
        case say(String, asks: UUID? = nil)
        case listen, hush
        case ask(String), stop(UUID), reply(UUID, Reply)
    }
    private var card: Card?
    /// The question was said to its end. Until then nobody can say yes to it.
    private var isRead = false
    private var seen: [UUID: Turn.State]?
    private var last: Act?
    private let skip: String
    public init(_ frame: Frame = .meta) { skip = frame.skip }

    /// The Mac has news. Nothing is said about what was over before you put them on.
    public mutating func follow(_ state: MacState) -> [Act] {
        if state.cards.first?.id != card?.id {
            let was = card
            (card, isRead) = (state.cards.first, false)
            if let card { return say(question(card), asks: card.id) }
            // Somebody answered it elsewhere.
            if was != nil { return [.hush] }
        }
        // One thing at a time. What finished meanwhile is told after the question.
        guard card == nil else { return [] }
        let before = seen
        seen = Dictionary(state.turns.map { ($0.id, $0.state) }) { $1 }
        guard let before else { return [] }
        return state.turns.filter { $0.state != .working && (before[$0.id] ?? .working) == .working }.flatMap { say(Self.result($0)) }
    }
    /// A question was said to its end.
    public mutating func said(_ asked: UUID?) { if asked != nil, asked == card?.id { isRead = true } }
    /// Two taps, or a swipe forward: talk. While there's a question, only after hearing all of it.
    public mutating func talk() -> [Act] {
        if let card, !isRead { return say(question(card), asks: card.id) }
        return [.hush, .listen]
    }
    /// Three taps, or a swipe back: say that again.
    public mutating func again() -> [Act] { last.map { [.hush, $0] } ?? [] }

    /// What you said, once it's words. `working` is the job a "stop" would mean.
    public mutating func heard(_ words: String, working: UUID? = nil) -> [Act] {
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines), plain = words.lowercased().filter { $0.isLetter || $0 == " " }
        guard !words.isEmpty else { return [] }
        if let card {
            // Just the word, so a sentence with a yes in it never is one.
            switch plain {
            case "no": return answer(card, .no)
            case "yes" where !isRead: return say(question(card), asks: card.id)
            case "yes" where !Self.isSayable(card): return [.say("Look at your phone for this one.")]
            case "yes": return answer(card, .yes)
            default: return [.say("\(skip), then only yes or no.")]
            }
        }
        if plain == "stop", let working { return [.stop(working)] }
        return [.ask(words)] + say("\(words). On it.")
    }
    private mutating func answer(_ card: Card, _ reply: Reply) -> [Act] {
        (self.card, isRead) = (nil, false)
        return [.reply(card.id, reply), .say(reply == .no ? "No." : "Yes.")]
    }
    private mutating func say(_ words: String, asks: UUID? = nil) -> [Act] {
        let act = Act.say(words, asks: asks)
        last = act
        return [act]
    }

    /// A voice swallows signs, and nobody follows a long command by ear. Those need eyes.
    static func isSayable(_ card: Card) -> Bool { card.title.count + card.detail.count <= 280 && !card.detail.contains { "|;&$`<>*\\{}~".contains($0) } }
    private func question(_ card: Card) -> String {
        guard Self.isSayable(card) else { return "\(card.headline) Look at your phone for this one. Or \(skip.lowercased()), and say no." }
        return [card.title, card.detail, "\(skip), then say yes or no."].filter { !$0.isEmpty }.map { $0.last.map("?.!".contains) == true ? $0 : $0 + "." }.joined(separator: " ")
    }
    /// The result, and as much of the rest as you'd want to hear.
    static func result(_ turn: Turn) -> String {
        let more = (turn.more ?? "").filter { !"*`#|".contains($0) }.split(whereSeparator: \.isNewline).joined(separator: " ")
        guard !more.isEmpty else { return turn.headline }
        guard more.count > 300 else { return "\(turn.headline). \(more)" }
        let start = more.prefix(300), end = start.lastIndex(of: ".").map { start[...$0] } ?? start
        return "\(turn.headline). \(end) The rest is on your phone."
    }
}
