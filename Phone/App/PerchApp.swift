// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The iPhone app. Everything it shows lives in the PerchRemote package.

import AppIntents
import PerchKit
import PerchRemote
import SwiftUI
import UIKit

@main
struct PerchApp: App {
    @MainActor static let link = PerchRemote.Link.fromLaunch
    @MainActor static let glasses: Glasses = {
        #if DEBUG
            // `-wear YES` starts the real thing, to see that it does.
            if UserDefaults.standard.bool(forKey: "wear") { let real = Glasses(link: link); Task {
                await real.start(asking: false)
                if UserDefaults.standard.bool(forKey: "ring") { let isThrough = await real.tryRing(); try? (isThrough ? "through" : "refused").write(to: URL.documentsDirectory.appending(path: "ring"), atomically: true, encoding: .utf8) }
            }; return real }
            if UserDefaults.standard.bool(forKey: "demo") { return Glasses(link: link, showing: "Ray-Ban Meta") }
        #endif
        return Glasses(link: link)
    }()
    var body: some Scene {
        WindowGroup { RemoteView(link: Self.link, glasses: Self.glasses, first: UserDefaults.standard.string(forKey: "page") ?? "ask") }
    }
}

private extension PerchRemote.Link {
    /// `-demo YES` shows made-up things, for the pictures in the README. Otherwise it's the real Mac.
    @MainActor static var fromLaunch: PerchRemote.Link {
        #if DEBUG
            if UserDefaults.standard.bool(forKey: "demo") { return PerchRemote.Link(showing: .demo) }
            let link = PerchRemote.Link(vault: .keychain, name: UIDevice.current.name)
            link.rehearse()
            return link
        #else
            return PerchRemote.Link(vault: .keychain, name: UIDevice.current.name)
        #endif
    }
}

/// "Ask my Mac", from Siri, Shortcuts or the action button.
struct AskMac: AppIntent {
    static let title: LocalizedStringResource = "Ask my Mac"
    static let description = IntentDescription("Says one sentence to your Mac and gives back the answer.")
    @Parameter(title: "Sentence", requestValueDialog: "What should your Mac do?") var sentence: String

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let answer = await PerchApp.link.answer(sentence)
        return .result(value: answer, dialog: "\(answer)")
    }
}
/// For an automation in Shortcuts: when your glasses connect, Perch is there, even if you had closed it.
struct UseGlasses: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Use my glasses"
    static let description = IntentDescription("Lets you talk to your Mac through your glasses, with the phone in your pocket.")
    @MainActor func perform() async throws -> some IntentResult {
        await PerchApp.glasses.start()
        return .result()
    }
}
struct Shortcuts: AppShortcutsProvider {
    @AppShortcutsBuilder static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AskMac(), phrases: ["Ask my Mac with \(.applicationName)", "\(.applicationName), ask my Mac"], shortTitle: "Ask my Mac", systemImageName: "macbook")
        AppShortcut(intent: UseGlasses(), phrases: ["Use my glasses with \(.applicationName)"], shortTitle: "Use my glasses", systemImageName: "eyeglasses")
    }
}

#if DEBUG
    private extension PerchRemote.Link {
        /// A simulator has no camera and no fingers, so Phone/together.sh hands it the code and the words.
        @MainActor func rehearse() {
            let given = UserDefaults.standard
            if let code = given.string(forKey: "pair"), let url = URL(string: code), let invite = Invite(link: url) { pair(invite) }
            guard given.string(forKey: "say") != nil || given.string(forKey: "type") != nil else { return }
            Task {
                for _ in 0..<300 where status != .on { try? await Task.sleep(for: .milliseconds(100)) }
                if let words = given.string(forKey: "say") { send(.ask(words)) }
                if let words = given.string(forKey: "type") { send(.type(words)) }
            }
        }
    }
    private extension MacState {
        static var demo: MacState {
            var state = MacState()
            (state.name, state.battery, state.volume, state.brightness, state.dark) = ("Studio Mac", 82, 0.42, 0.7, true)
            state.playing = Playing(title: "Clair de Lune", artist: "Claude Debussy", app: "Spotify", isPlaying: true)
            state.apps = ["Safari", "Slack", "Notes", "Terminal", "Figma"]
            (state.canTouch, state.canSee) = (true, true)
            state.turns = [Turn(ask: "Chrome on the left, Slack on the right", answer: "$47.20 in November\n\nMost of it was the train.", state: .done, mess: Mess(windows: 2, files: 1)),
                           Turn(ask: "Find the invoice from March and tell me the total", step: "Adding it up", trail: ["folder.fill", "doc.text.fill", "terminal.fill"])]
            if UserDefaults.standard.bool(forKey: "done") { state.turns.removeLast() }
            if UserDefaults.standard.bool(forKey: "card") { state.cards = [Card(title: "Run this command?", detail: "git push origin main", from: "website", offersAlways: true)] }
            return state
        }
    }
#endif
