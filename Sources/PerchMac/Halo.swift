// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The light around the notch while a job is running: thin, slow and quiet.
//  Orange when it needs you, and one brighter breath when it's done.

import PerchUI
import SwiftUI

struct Halo<Outline: Shape>: View {
    enum Mood { case working, asking, done }
    let shape: Outline, mood: Mood?, still: Bool, at: Double?

    var body: some View {
        ZStack {
            if let mood {
                // Ten pictures a second are plenty for something this slow.
                TimelineView(.animation(minimumInterval: 0.1, paused: still || at != nil)) { now in
                    light(mood, at ?? now.date.timeIntervalSinceReferenceDate)
                }
                .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.9), value: mood).allowsHitTesting(false).accessibilityHidden(true)
    }
    private func light(_ mood: Mood, _ time: Double) -> some View {
        let breath = still ? 0.5 : 0.5 + 0.5 * sin(time * 1.5)
        let paint = AngularGradient(colors: colors(mood), center: .center, angle: .degrees(still ? 0 : (time * 26).truncatingRemainder(dividingBy: 360)))
        return ZStack {
            shape.stroke(paint, lineWidth: 9).blur(radius: 9).opacity(mood == .done ? 0.95 : 0.4 + 0.25 * breath)
            shape.stroke(paint, lineWidth: 2.5).blur(radius: 1.2).opacity(mood == .done ? 1 : 0.55 + 0.25 * breath)
        }
    }
    /// The bird's own blue and orange.
    private func colors(_ mood: Mood) -> [Color] {
        let blue = Color(red: 0.36, green: 0.60, blue: 0.95), orange = Color(red: 0.98, green: 0.50, blue: 0.24)
        return switch mood {
        case .working: [blue, blue.opacity(0.25), orange, blue.opacity(0.25), blue]
        case .asking: [orange, orange.opacity(0.6), orange]
        case .done: [blue, .white, orange, .white, blue]
        }
    }
}
