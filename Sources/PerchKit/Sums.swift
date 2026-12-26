// SPDX-License-Identifier: GPL-3.0-or-later
//
//  "What's 16 times 5?" A small calculator that reads words.

import Foundation

public enum Sums {
    public static func answer(_ text: String) -> String? {
        var line = text.lowercased()
        for opener in ["what's ", "what is ", "whats ", "calculate ", "how much is ", "work out "] { line = line.dropping(opener) ?? line }
        for (word, sign) in [("multiplied by", "*"), ("divided by", "/"), ("to the power of", "^"), ("square root of", "√"), ("percent of", "%*"), ("% of", "%*"), ("percent", "%"),
                             ("plus", "+"), ("minus", "-"), ("times", "*"), ("over", "/"), ("squared", "^2"), ("cubed", "^3"), ("×", "*"), ("÷", "/"), ("−", "-")] {
            line = line.replacingOccurrences(of: word, with: sign)
        }
        line = line.replacingOccurrences(of: #"(?<=\d) ?x ?(?=\d)"#, with: "*", options: .regularExpression)
        line = line.replacingOccurrences(of: #"(?<=\d),(?=\d{3})"#, with: "", options: .regularExpression)
        line = line.replacingOccurrences(of: "the ", with: "").replacingOccurrences(of: " ", with: "")
        // Something has to be worked out: a bare number, a date or a phone number isn't a sum.
        guard line.range(of: #"^[0-9.+*/^%()√-]+$"#, options: .regularExpression) != nil,
              line.range(of: #"√\d|[0-9)%]\s*[+*/^-]\s*[0-9(√-]"#, options: .regularExpression) != nil,
              line.range(of: #"^\d+(-\d+){2,}$|^\d+(/\d+){2,}$"#, options: .regularExpression) == nil else { return nil }
        var reader = Reader(text: Array(line))
        guard let value = reader.sum(), reader.at == reader.text.count, value.isFinite else { return nil }
        return show(value)
    }

    static func show(_ value: Double) -> String {
        let style = NumberFormatter()
        style.locale = Locale(identifier: "en_US")
        style.numberStyle = .decimal
        style.maximumFractionDigits = abs(value) < 1 ? 6 : 4
        return style.string(from: value as NSNumber) ?? "\(value)"
    }

    private struct Reader {
        let text: [Character]
        var at = 0
        var depth = 0
        var next: Character? { at < text.count ? text[at] : nil }

        mutating func take(_ wanted: Character) -> Bool {
            guard next == wanted else { return false }
            at += 1
            return true
        }
        mutating func sum() -> Double? {
            guard var value = product() else { return nil }
            while true {
                if take("+") { guard let more = product() else { return nil }; value += more } else if take("-") { guard let less = product() else { return nil }; value -= less } else { return value }
            }
        }
        mutating func product() -> Double? {
            guard var value = power() else { return nil }
            while true {
                if take("*") { guard let more = power() else { return nil }; value *= more } else if take("/") { guard let less = power(), less != 0 else { return nil }; value /= less } else { return value }
            }
        }
        mutating func power() -> Double? {
            // A minus belongs to the whole power, as on paper: -2^2 is -4.
            if take("-") { return power().map { -$0 } }
            guard var value = one() else { return nil }
            while take("%") { value /= 100 }
            if take("^") { guard let up = power() else { return nil }; value = pow(value, up) }
            return value
        }
        mutating func one() -> Double? {
            if take("√") { return one().flatMap { $0 >= 0 ? $0.squareRoot() : nil } }
            if take("(") {
                depth += 1
                defer { depth -= 1 }
                guard depth < 30, let value = sum(), take(")") else { return nil }
                return value
            }
            let start = at
            while let c = next, c.isNumber || c == "." { at += 1 }
            return Double(String(text[start..<at]))
        }
    }
}
