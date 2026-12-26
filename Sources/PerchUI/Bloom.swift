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
    /// How often it's drawn, every second. In the notch it's so small that a third less looks the same.
    let times: Double
    @Environment(\.accessibilityReduceMotion) private var still

    public init(_ mood: Mood, level: Double = 0, at: Double? = nil, times: Double = 30) { (self.mood, self.level, self.at, self.times) = (mood, level, at, times) }

    public var body: some View {
        Group {
            if let at { drawing(at) } else {
                // A resting bloom is a still picture, so it costs nothing.
                TimelineView(.animation(minimumInterval: 1 / times, paused: still || mood == .resting || mood == .asking)) { drawing(mood == .resting || mood == .asking ? 0 : $0.date.timeIntervalSinceReferenceDate) }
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

/// A clear day that drifts, warm when there's a question. While the Mac works,
/// small signs stream up through it. Web/public/sky.js draws the same as a shader.
public struct Sky: View {
    let isWarm: Bool, isWorking: Bool, at: Double?
    @Environment(\.accessibilityReduceMotion) private var still
    /// Pass a moment for a sky that stands still.
    public init(isWarm: Bool = false, isWorking: Bool = false, at: Double? = nil) { (self.isWarm, self.isWorking, self.at) = (isWarm, isWorking, at) }

    public var body: some View {
        ZStack {
            moving(20) { mesh($0, Self.day) }
            if isWarm { moving(20) { mesh($0, Self.dusk) }.transition(.opacity) }
            if isWorking { moving(15) { signs($0) }.transition(.opacity) }
        }
        .animation(.easeInOut(duration: 0.7), value: isWarm).animation(.easeInOut(duration: 0.9), value: isWorking).ignoresSafeArea().accessibilityHidden(true).allowsHitTesting(false)
    }
    @ViewBuilder private func moving(_ times: Double, @ViewBuilder _ draw: @escaping (Double) -> some View) -> some View {
        if let at { draw(at) } else if still { draw(8) } else { TimelineView(.animation(minimumInterval: 1 / times)) { draw($0.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86400)) } }
    }

    private static let day = [0x1A59DE, 0x2C6CF0, 0x6B6BFA, 0x2A7DF2, 0x4A9CFF, 0x4F78F6, 0x319CF7, 0x2F8CF3, 0x3FB4FC, 0x5CCCFF, 0x8FE4FF, 0x5CC8FF].map { Color(hex: $0) }
    private static let dusk = [0x6652E5, 0x9A58D0, 0xFF9476, 0xB557B4, 0xE8649A, 0xEE6E86, 0xE86486, 0xF2807A, 0xF58A78, 0xFF9C74, 0xFFB887, 0xFFAE80].map { Color(hex: $0) }
    /// Three across, four down. The edges stay, the middle wanders.
    private func mesh(_ time: Double, _ inks: [Color]) -> some View {
        let sway = { (speed: Double, start: Double, far: Double) in Float(sin(time * speed + start) * far) }
        return MeshGradient(width: 3, height: 4, points: [
            [0, 0], [0.5 + sway(0.23, 0, 0.18), 0], [1, 0],
            [0, 0.34 + sway(0.31, 1, 0.10)], [0.5 + sway(0.27, 2, 0.24), 0.34 + sway(0.36, 3, 0.11)], [1, 0.30 + sway(0.29, 4, 0.10)],
            [0, 0.68 + sway(0.26, 5, 0.09)], [0.5 + sway(0.33, 6, 0.24), 0.68 + sway(0.24, 7, 0.10)], [1, 0.70 + sway(0.35, 8, 0.09)],
            [0, 1], [0.5 + sway(0.21, 9, 0.2), 1], [1, 1],
        ], colors: inks)
    }
    private func signs(_ time: Double) -> some View {
        Canvas { canvas, size in
            let ink = ".:-=+*^".map { canvas.resolve(Text(String($0)).font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundStyle(.white)) }
            let wide = 14.0, tall = 20.0
            for y in 0..<Int(size.height / tall + 1) {
                for x in 0..<Int(size.width / wide + 1) {
                    let (dx, dy) = (Double(x), Double(y))
                    let a = sin(dx * 0.35 + sin(dy * 0.21 - time * 0.9) * 1.6), b = sin(dy * 0.28 + time * 1.4 + cos(dx * 0.23 + time * 0.4) * 1.7)
                    let much = pow(max(0, (a + b) / 4 + 0.5), 1.5), sign = Int(much * 7.99)
                    guard sign > 0 else { continue }
                    let spot = CGPoint(x: (dx + 0.5) * wide, y: (dy + 0.5) * tall)
                    // Quieter in the middle, where the words are.
                    let away = min(max((hypot(spot.x / size.width - 0.5, spot.y / size.height - 0.52) - 0.1) / 0.52, 0), 1)
                    canvas.opacity = (0.12 + 0.5 * much) * (0.28 + 0.72 * away)
                    canvas.draw(ink[sign - 1], at: spot)
                }
            }
        }
    }
}

/// The sky, coming up from the bottom of the black island. It's drawn once and only slides when you go
/// along the ideas, so an open island that nobody touches costs nothing.
public struct Horizon: View {
    let isWarm: Bool, along: Double
    /// `along` is how far you are, 0 to 1.
    public init(isWarm: Bool = false, along: Double = 0) { (self.isWarm, self.along) = (isWarm, along) }
    public var body: some View {
        GeometryReader { space in
            Sky(isWarm: isWarm, at: 8).frame(width: space.size.width * 1.6).offset(x: -space.size.width * 0.6 * along).animation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.5), value: along)
        }
        .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.48), location: 0.5), .init(color: .black.opacity(0.86), location: 1)], startPoint: .top, endPoint: .bottom) }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

public extension Color {
    init(hex: Int) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
}
