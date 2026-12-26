// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The orb. It's how you know what Perch is doing without reading anything:
//  a quiet ring when it waits, a ring that moves with your voice when it
//  listens, a turning ball of dots when it thinks. Drawn from scratch, after
//  the feeling of Atticus's own.

import SwiftUI

public struct Orb: View {
    public enum Mood: Equatable, Sendable { case resting, listening, thinking, asking }
    let mood: Mood
    /// How loud you are, 0 to 1.
    let level: Double
    /// For a picture of one moment.
    let at: Double?
    @Environment(\.accessibilityReduceMotion) private var still

    public init(_ mood: Mood, level: Double = 0, at: Double? = nil) { (self.mood, self.level, self.at) = (mood, level, at) }

    public var body: some View {
        Group {
            if let at { drawing(at) } else {
                // A resting orb is a still picture, so it costs nothing.
                TimelineView(.animation(minimumInterval: 1 / 40, paused: still || mood == .resting)) { drawing(mood == .resting ? 0 : $0.date.timeIntervalSinceReferenceDate) }
            }
        }
        .accessibilityHidden(true)
    }

    private func drawing(_ time: Double) -> some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) / 2, middle = CGPoint(x: size.width / 2, y: size.height / 2)
            if mood == .thinking { ball(&context, middle, radius, time) } else { ring(&context, middle, radius, time) }
        }
    }

    private func ring(_ context: inout GraphicsContext, _ middle: CGPoint, _ radius: Double, _ time: Double) {
        let count = radius < 14 ? 18 : radius < 30 ? 30 : 48
        let loud = mood == .listening ? 0.25 + level * 0.75 : mood == .asking ? 0.3 : 0.12
        for index in 0..<count {
            let turn = Double(index) / Double(count) * 2 * .pi
            let wave = sin(turn * 3 + time * 2.1) * 0.5 + sin(turn * 2 - time * 1.4) * 0.35 + sin(turn * 5 + time * 3.3) * 0.15 * loud
            let far = radius * (0.76 + 0.14 * wave * loud), long = radius * (0.13 + 0.11 * loud * (0.5 + 0.5 * wave))
            var mark = Path()
            mark.move(to: point(middle, turn, far - long / 2))
            mark.addLine(to: point(middle, turn, far + long / 2))
            context.stroke(mark, with: .color(tint.opacity(0.55 + 0.4 * (0.5 + 0.5 * wave))), style: StrokeStyle(lineWidth: max(1.1, radius * 0.055), lineCap: .round))
        }
    }

    private func ball(_ context: inout GraphicsContext, _ middle: CGPoint, _ radius: Double, _ time: Double) {
        let count = radius < 14 ? 46 : radius < 30 ? 90 : 170
        for index in 0..<count {
            // Evenly spread over a sphere, the way seeds sit in a sunflower.
            let up = 1 - 2 * (Double(index) + 0.5) / Double(count), around = Double(index) * 2.39996 + time * 0.9
            let wide = (1 - up * up).squareRoot(), tilt = 0.42
            let x = cos(around) * wide, z = sin(around) * wide
            let y = up * cos(tilt) - z * sin(tilt), near = up * sin(tilt) + z * cos(tilt)
            let pulse = 0.5 + 0.5 * sin(time * 2.6 - up * 3.2)
            let dot = radius * (0.028 + 0.034 * (near + 1) / 2) * (radius < 14 ? 1.9 : 1)
            let place = CGPoint(x: middle.x + x * radius * 0.86, y: middle.y + y * radius * 0.86)
            context.fill(Path(ellipseIn: CGRect(x: place.x - dot, y: place.y - dot, width: dot * 2, height: dot * 2)), with: .color(tint.opacity(0.12 + 0.6 * (near + 1) / 2 * (0.55 + 0.45 * pulse))))
        }
    }

    private var tint: Color { mood == .asking ? Ink.ask : Ink.solid }
    private func point(_ middle: CGPoint, _ turn: Double, _ far: Double) -> CGPoint { CGPoint(x: middle.x + cos(turn) * far, y: middle.y + sin(turn) * far) }
}
