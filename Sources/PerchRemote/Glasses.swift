// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Talk to your Mac through glasses, while the phone stays in your pocket.
//  To the phone they're a headset: two taps on the frame mean "next song", and
//  that's how you start talking (on Google's it's a swipe forward). Your voice becomes words on the phone, the
//  words go to the Mac, and the answer is said in your ear. Whisper decides what.

import AVFoundation
import PerchKit
import PerchUI
import SwiftUI
#if os(iOS)
    import MediaPlayer
#endif

@MainActor @Observable
public final class Glasses {
    public private(set) var isOn = false
    /// What they call themselves, once they're on your nose.
    public private(set) var name: String?
    public private(set) var isSpeaking = false
    public private(set) var trouble: String?
    /// Remembered, so the automation in Shortcuts knows it too.
    public private(set) var frame = Frame(rawValue: UserDefaults.standard.string(forKey: "frame") ?? "") ?? .meta
    let ear = Ear()
    @ObservationIgnored private let link: Link
    @ObservationIgnored private let voice = Voice()
    @ObservationIgnored private var whisper = Whisper()
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var hearing: Task<Void, Never>?
    @ObservationIgnored private var hum: AVAudioPlayer?
    @ObservationIgnored private var note: AVAudioPlayer?
    @ObservationIgnored private var isDone = false
    @ObservationIgnored private var taps: [Any] = []
    #if os(iOS)
        @ObservationIgnored private var call: Call?
    #endif

    public init(link: Link) { self.link = link }
    /// For pictures: looks like these are on.
    public init(link: Link, showing name: String, frame: Frame = .meta) { (self.link, self.name, isOn, self.frame) = (link, name, true, frame) }

    /// `asking` is only off in the simulator, where nobody can allow the microphone.
    public func start(_ frame: Frame? = nil, asking: Bool = true) async {
        guard !isOn else { return }
        if let frame { self.frame = frame; UserDefaults.standard.set(frame.rawValue, forKey: "frame") }
        trouble = nil
        guard link.home != nil else { return trouble = "Scan your Mac first" }
        if asking { guard await Ear.ask() else { return trouble = "Allow the microphone" } }
        // They may have pressed twice while iOS was asking.
        guard !isOn else { return }
        (whisper, isOn) = (Whisper(self.frame), true)
        do { try open() } catch { stop(); return trouble = "The sound didn't start" }
        link.start()
        following = Task { [weak self] in
            while !Task.isCancelled {
                if let self, link.status == .on, hearing == nil, name != nil { act(whisper.follow(link.state)) }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }
    public func stop() {
        isOn = false
        following?.cancel()
        hearing?.cancel()
        (following, hearing) = (nil, nil)
        ear.cancel()
        hush()
        close()
    }

    private func act(_ all: [Whisper.Act]) {
        for one in all {
            switch one {
            case .say(let words, let asks): say(words, asks)
            case .hush: hush()
            case .listen: listen()
            case .ask(let words): link.send(.ask(words))
            case .stop(let turn): link.send(.stop(turn))
            case .reply(let card, let reply):
                link.send(.reply(card: card, reply))
                link.state.cards.removeAll { $0.id == card }
            }
        }
    }
    private func say(_ words: String, _ asks: UUID?) {
        // Never out loud from the phone itself. Whatever it was, it's still on the screen.
        guard name != nil else { return }
        isSpeaking = true
        voice.say(words) { [weak self] in
            guard let self else { return }
            whisper.said(asks)
            isSpeaking = voice.isBusy
        }
    }
    private func hush() { voice.hush(); isSpeaking = false }

    // MARK: Taps

    private func twice() { if ear.isOn { finish() } else { act(whisper.talk()) } }
    private func once() { if ear.isOn { finish() } else { hush() } }
    private func thrice() { if !ear.isOn { act(whisper.again()) } }
    /// For the button on the phone: the same as two taps.
    func press() { twice() }

    // MARK: Listening

    private func listen() {
        guard hearing == nil, name != nil else { return }
        hearing = Task { [weak self] in
            await self?.hear()
            self?.hearing = nil
        }
    }
    private func finish() { isDone = true }
    private func hear() async {
        isDone = false
        await turn(toEar: true)
        await ear.start()
        // Refused in your pocket, so ask again as a call.
        if ear.isRefused, await ring() { await ear.start() }
        if let problem = ear.trouble { await turn(toEar: false); trouble = problem; return say("I can't hear you. Look at your phone.", nil) }
        // Done when you've been quiet for a moment, or when you say so with a tap.
        var before = "", quiet = 0
        for tick in 0..<600 where !Task.isCancelled && ear.isOn && !isDone {
            try? await Task.sleep(for: .milliseconds(100))
            (quiet, before) = (ear.words == before ? quiet + 1 : 0, ear.words)
            if quiet >= (before.isEmpty ? 60 : 14) || tick == 599 { break }
        }
        let words = await ear.finish()
        await turn(toEar: false)
        guard !Task.isCancelled, isOn else { return }
        guard link.status == .on else { return say("Your Mac isn't answering.", nil) }
        act(whisper.heard(words, working: link.state.turns.last { $0.state == .working }?.id))
    }

    // MARK: Sound

    #if os(iOS)
        private var session: AVAudioSession { .sharedInstance() }
        /// A player that plays nothing. It's how the taps come here, and how iOS lets this go on while the phone is locked.
        private func open() throws {
            ear.isGuest = true
            try session.setCategory(.playback)
            try session.setActive(true)
            hum = try AVAudioPlayer(data: Tone.wave(seconds: 1, loud: 0))
            hum?.numberOfLoops = -1
            hum?.play()
            note = try AVAudioPlayer(data: Tone.wave(seconds: 0.14, loud: 0.3))
            MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle: "Perch", MPMediaItemPropertyArtist: "\(frame.skip), talk", MPNowPlayingInfoPropertyIsLiveStream: true, MPNowPlayingInfoPropertyPlaybackRate: 1.0]
            let center = MPRemoteCommandCenter.shared()
            tap(center.nextTrackCommand) { $0.twice() }
            tap(center.previousTrackCommand) { $0.thrice() }
            for command in [center.togglePlayPauseCommand, center.playCommand, center.pauseCommand] { tap(command) { $0.once() } }
            look(at: AVAudioSession.routeChangeNotification) { $0.look() }
            // After a phone call, but not after our own.
            look(at: AVAudioSession.interruptionNotification) { me in if me.isOn, me.hearing == nil { try? me.session.setActive(true); me.hum?.play() } }
            look()
        }
        private func tap(_ command: MPRemoteCommand, _ does: @escaping @MainActor @Sendable (Glasses) -> Void) {
            command.isEnabled = true
            taps.append((command, command.addTarget { @Sendable [weak self] _ in Task { @MainActor in if let self { does(self) } }; return .success }))
        }
        private func look(at name: Notification.Name, _ does: @escaping @MainActor @Sendable (Glasses) -> Void) {
            taps.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { @Sendable [weak self] _ in Task { @MainActor in if let self { does(self) } } })
        }
        private func close() {
            for one in taps { if let (command, target) = one as? (MPRemoteCommand, Any) { command.removeTarget(target) } else { NotificationCenter.default.removeObserver(one) } }
            taps = []
            hum?.stop()
            if let call { self.call = nil; Task { await call.end(); call.close() } }
            (hum, note, name) = (nil, nil, nil)
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            ear.isGuest = false
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
        /// Only what sits on your head counts. Taken off, they go quiet.
        private func look() {
            let near: Set<AVAudioSession.Port> = [.bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .headphones]
            name = session.currentRoute.outputs.first { near.contains($0.portType) }?.portName
            if name == nil, hearing == nil { hush() }
        }
        /// Good sound and a microphone don't go together over Bluetooth, so it changes over for as long as you talk.
        private func turn(toEar: Bool) async {
            guard isOn else { return }
            if toEar {
                note?.play()
                try? await Task.sleep(for: .milliseconds(200))
                hum?.pause()
                try? session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetoothHFP])
                if let near = session.availableInputs?.first(where: { $0.portType == .bluetoothHFP }) {
                    try? session.setPreferredInput(near)
                    for _ in 0..<25 where session.currentRoute.inputs.first?.portType != .bluetoothHFP { try? await Task.sleep(for: .milliseconds(80)) }
                }
            } else {
                await call?.end()
                guard isOn else { return }
                // They need a moment to change back, and nothing is said until they have. After a call iOS may need asking twice.
                for _ in 0..<40 {
                    if hum?.isPlaying != true { try? session.setCategory(.playback); try? session.setActive(true); hum?.play() }
                    look()
                    if name != nil, hum?.isPlaying == true { break }
                    try? await Task.sleep(for: .milliseconds(80))
                }
            }
        }
        private func ring() async -> Bool {
            let line = call ?? Call()
            line.hungUp = { [weak self] in self?.finish() }
            line.letGo = { [weak self] in self?.hum?.pause(); try? self?.session.setActive(false) }
            call = line
            // Until iOS takes the call, the silence keeps this awake.
            try? session.setCategory(.playback)
            hum?.play()
            return await line.begin() && isOn
        }
        /// `-ring YES` in the simulator: does iOS let it through?
        public func tryRing() async -> String {
            let isThrough = await ring()
            await turn(toEar: false)
            let isBack = isOn && hum?.isPlaying == true
            return "\(isThrough && isBack ? "through" : "stuck"): \((call?.story ?? []).joined(separator: ", ")), \(isBack ? "back" : "silent")"
        }
    #else
        // The Mac only builds this, for the checks and the pictures.
        private func open() throws {}
        private func close() { name = nil }
        private func turn(toEar: Bool) async {}
        private func ring() async -> Bool { false }
    #endif
}

/// Says one thing after the other, with a voice that lives on the phone.
@MainActor
private final class Voice: NSObject, AVSpeechSynthesizerDelegate {
    private let mouth = AVSpeechSynthesizer()
    private var waiting: [ObjectIdentifier: (AVSpeechUtterance, () -> Void)] = [:]
    override init() { super.init(); mouth.delegate = self }
    var isBusy: Bool { !waiting.isEmpty }
    /// `then` only comes when all of it was said.
    func say(_ words: String, then: @escaping () -> Void) {
        let one = AVSpeechUtterance(string: words)
        waiting[ObjectIdentifier(one)] = (one, then)
        mouth.speak(one)
    }
    func hush() { waiting = [:]; mouth.stopSpeaking(at: .immediate) }
    nonisolated func speechSynthesizer(_ mouth: AVSpeechSynthesizer, didFinish one: AVSpeechUtterance) {
        let which = ObjectIdentifier(one)
        Task { @MainActor in self.waiting.removeValue(forKey: which)?.1() }
    }
}

/// A short note, or silence, made here so there's no file to ship.
enum Tone {
    static func wave(seconds: Double, loud: Double, rate: Int = 22_050) -> Data {
        let count = Int(seconds * Double(rate))
        var out = Data()
        func put(_ words: String) { out.append(contentsOf: words.utf8) }
        func put<Number: FixedWidthInteger>(_ number: Number) { withUnsafeBytes(of: number.littleEndian) { out.append(contentsOf: $0) } }
        put("RIFF"); put(UInt32(36 + count * 2)); put("WAVEfmt "); put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16)); put("data"); put(UInt32(count * 2))
        for at in 0..<count {
            let time = Double(at) / Double(rate), fade = min(time, seconds - time) / 0.03
            put(Int16(sin(time * 880 * 2 * .pi) * loud * min(fade, 1) * 32_000))
        }
        return out
    }
}

/// One big button. The rest happens with the phone in your pocket.
public struct GlassesPage: View {
    let glasses: Glasses, at: Double?
    public init(glasses: Glasses, at: Double? = nil) { (self.glasses, self.at) = (glasses, at) }
    private var title: String { glasses.ear.isOn ? glasses.ear.words.isEmpty ? "Listening" : glasses.ear.words.newest : glasses.isSpeaking ? "Speaking" : !glasses.isOn ? "Which glasses?" : glasses.name == nil ? "Put them on" : "Ready" }
    public var body: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            Button { glasses.press() } label: { Bloom(glasses.ear.isOn ? .listening : .resting, level: glasses.ear.level, at: at).frame(maxWidth: 260, maxHeight: 260).contentShape(Rectangle()) }.buttonStyle(.plain).disabled(!glasses.isOn).accessibilityLabel("Talk")
            Text(title).font(.fig(52)).tracking(-2).multilineTextAlignment(.center).minimumScaleFactor(0.5).lineLimit(2).contentTransition(.opacity)
            if let trouble = glasses.trouble { Text(trouble).font(.system(size: 17)).multilineTextAlignment(.center) } else {
                HStack(spacing: 10) {
                    Image(systemName: "eyeglasses")
                    Text(!glasses.isOn ? "In your ear" : glasses.name == nil ? "Not connected" : "\(glasses.frame.skip), talk").lineLimit(1)
                    if glasses.isOn { Circle().fill(glasses.name == nil ? Ink.ask : Ink.good).frame(width: 10, height: 10) }
                }
                .font(.fig(20)).padding(.horizontal, 22).frame(height: 56).background(Ink.shade, in: Capsule()).accessibilityElement(children: .combine)
            }
            Spacer(minLength: 0)
            // Pressing whose they are starts it.
            if glasses.isOn { Button { glasses.stop() } label: { Text("Stop").frame(maxWidth: .infinity) }.buttonStyle(Pill(tall: 64)) } else {
                HStack(spacing: 12) { ForEach(Frame.allCases, id: \.self) { one in Button { Task { await glasses.start(one) } } label: { Text(one.rawValue).frame(width: 110) }.buttonStyle(Pill(main: true, tall: 64)).accessibilityHint("\(one.skip), talk") } }
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 6).frame(maxWidth: .infinity, maxHeight: .infinity).animation(.spring(response: 0.36, dampingFraction: 1), value: title)
        .sensoryFeedback(.success, trigger: glasses.name) { $1 != nil }
    }
}
