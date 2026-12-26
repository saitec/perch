// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The bloom: four petals of glass around an arrow that points at the notch.
//  It's how you know what Perch is doing without reading anything. It rests,
//  swells with your voice, turns while it works and goes warm when it needs a
//  yes. The same shape as Web/public/bloom.js and Mac/art/bloom.py.

import SwiftUI

public struct Bloom: View {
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
                // A resting bloom is a still picture, so it costs nothing.
                TimelineView(.animation(minimumInterval: 1 / 30, paused: still || mood == .resting || mood == .asking)) { drawing(mood == .resting || mood == .asking ? 0 : $0.date.timeIntervalSinceReferenceDate) }
            }
        }
        .accessibilityHidden(true)
    }

    private func drawing(_ time: Double) -> some View {
        Canvas { canvas, size in
            let whole = min(size.width, size.height), middle = CGPoint(x: size.width / 2, y: size.height / 2), space = CGRect(origin: .zero, size: size)
            let swell = mood == .thinking ? 0.45 : mood == .listening ? 0.15 + level * 0.85 : 0, turn = mood == .thinking ? (time * 0.9).truncatingRemainder(dividingBy: .pi / 2) : 0
            let shape = Self.petals(middle, whole, time: time, swell: swell, turn: turn), ink = mood == .asking ? Self.warm : Self.cool
            let at = { (x: Double, y: Double) in CGPoint(x: middle.x + (x - 0.5) * whole, y: middle.y + (y - 0.5) * whole) }
            canvas.drawLayer { layer in
                layer.clip(to: shape)
                layer.fill(Path(space), with: .linearGradient(Gradient(stops: ink.fill), startPoint: at(0.56, 0.14), endPoint: at(0.44, 0.88)))
                layer.fill(Path(space), with: .radialGradient(Gradient(colors: [ink.deep.opacity(0.6), ink.deep.opacity(0)]), center: at(0.54, 0.72), startRadius: 0, endRadius: whole * 0.2))
                // Soft white walls: a wide pale one, then a narrow bright one.
                layer.drawLayer { wall in
                    wall.addFilter(.blur(radius: whole * 0.030))
                    wall.stroke(shape, with: .color(ink.wall.opacity(0.85)), lineWidth: whole * 0.135)
                }
                layer.drawLayer { wall in
                    wall.addFilter(.blur(radius: whole * 0.014))
                    wall.stroke(shape, with: .color(.white), lineWidth: whole * 0.085)
                }
            }
            // The arrow stays upright and hops a little while it works.
            let lift = mood == .thinking ? -abs(sin(time * 2.6)) * 0.022 : 0
            canvas.drawLayer { layer in
                layer.addFilter(.shadow(color: ink.deep.opacity(0.5), radius: whole * 0.03, y: whole * 0.012))
                let arrow = Self.arrow(middle, whole, lift: lift), dark = GraphicsContext.Shading.linearGradient(Gradient(colors: Self.night), startPoint: at(0.5, 0.35), endPoint: at(0.5, 0.65))
                // Both as one, or the edge would throw its shadow on the middle.
                layer.drawLayer { one in
                    one.fill(arrow, with: dark)
                    one.stroke(arrow, with: dark, style: StrokeStyle(lineWidth: whole * 0.072, lineJoin: .round))
                }
            }
        }
    }

    private static let cool = (fill: stops(0x7DEAFF, 0x45D3FB, 0x2EA5F7, 0x3B7DF2, 0x5B6EF5), deep: Color(hex: 0x4B57EE), wall: Color(hex: 0xC8F8FF))
    private static let warm = (fill: stops(0xFFE9A8, 0xFFC56B, 0xFF9A5F, 0xFB6F78, 0xC65AD6), deep: Color(hex: 0xBE46C8), wall: Color(hex: 0xFFF0D6))
    private static let night = [0x0A5A78, 0x043A74, 0x030A62, 0x02003C].map { Color(hex: $0) }
    private static func stops(_ inks: Int...) -> [Gradient.Stop] { zip(inks, [0, 0.3, 0.52, 0.72, 1]).map { Gradient.Stop(color: Color(hex: $0), location: $1) } }

    /// Four round petals, melted together. Each has its own breath, one after the other.
    static func petals(_ middle: CGPoint, _ whole: Double, time: Double = 0, swell: Double = 0, turn: Double = 0) -> Path {
        var path = Path()
        for step in 0..<144 {
            let way = Double(step) / 144 * 2 * .pi
            let sum = (0..<4).reduce(0.0) { sum, one in
                let near = cos(way - .pi / 4 - .pi / 2 * Double(one) - turn)
                return near > 0 ? sum + pow(near * (1 + 0.075 * swell * sin(time * (1.3 + 2.2 * swell) - Double(one) * .pi / 2)), 12) : sum
            }
            let far = pow(sum, 1 / 12) * whole * 0.418 * (1 + 0.03 * swell), point = CGPoint(x: middle.x + cos(way) * far, y: middle.y + sin(way) * far)
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
    private static func arrow(_ middle: CGPoint, _ whole: Double, lift: Double) -> Path {
        var path = Path()
        path.addLines([(0, -0.56), (0.52, 0.46), (0, 0.20), (-0.52, 0.46)].map { x, y in CGPoint(x: middle.x + x * 0.212 * whole, y: middle.y + (0.003 + y * 0.212 + lift) * whole) })
        path.closeSubpath()
        return path
    }
}

/// A clear day: deep above, bright below, a few clouds. The phone lives in it.
public struct Sky: View {
    let isWarm: Bool
    public init(isWarm: Bool = false) { self.isWarm = isWarm }
    public var body: some View {
        ZStack {
            day([0x2370E8, 0x2F8CF3, 0x44B8FB, 0x7DEAFF], corner: 0x6673F6, clouds: 1)
            day([0x6A58EA, 0xE0668C, 0xF58A78, 0xFFAB7C], corner: 0xFF9A7A, clouds: 0.35).opacity(isWarm ? 1 : 0)
        }
        .animation(.easeInOut(duration: 0.7), value: isWarm).ignoresSafeArea().accessibilityHidden(true)
    }
    private func day(_ inks: [Int], corner: Int, clouds: Double) -> some View {
        Canvas { canvas, size in
            let all = CGRect(origin: .zero, size: size), long = max(size.width, size.height)
            canvas.fill(Path(all), with: .linearGradient(Gradient(stops: zip(inks, [0, 0.52, 0.78, 1]).map { .init(color: Color(hex: $0), location: $1) }), startPoint: CGPoint(x: size.width * 0.6, y: 0), endPoint: CGPoint(x: size.width * 0.4, y: size.height)))
            canvas.fill(Path(all), with: .radialGradient(Gradient(colors: [Color(hex: corner), Color(hex: corner).opacity(0)]), center: CGPoint(x: size.width, y: 0), startRadius: 0, endRadius: long * 0.5))
            canvas.addFilter(.blur(radius: long * 0.022))
            for (x, y, wide) in [(-0.02, 1.02, 0.13), (0.20, 1.06, 0.10), (1.02, 0.97, 0.15), (0.80, 1.04, 0.11), (0.55, 1.10, 0.10)] {
                let far = long * wide
                canvas.fill(Path(ellipseIn: CGRect(x: size.width * x - far, y: size.height * y - far, width: far * 2, height: far * 2)), with: .color(.white.opacity(0.75 * clouds)))
            }
        }
    }
}

public extension Color {
    init(hex: Int) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
}
