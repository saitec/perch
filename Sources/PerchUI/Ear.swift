// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Hears you, on this device. If the device can't turn speech into words by
//  itself, it says so instead of sending your voice anywhere.

import AVFoundation
import Speech
import SwiftUI

@MainActor @Observable
public final class Ear {
    public private(set) var words = ""
    public private(set) var level = 0.0
    public private(set) var isOn = false
    public private(set) var trouble: String?
    /// The microphone itself was refused, not a permission or the words.
    @ObservationIgnored public private(set) var isRefused = false
    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var isFinal = false
    @ObservationIgnored private var isEnding = false
    /// Somebody else looks after the sound (Glasses), so it leaves that alone.
    @ObservationIgnored public var isGuest = false
    /// Goes up with every start and stop, so an answer that comes late finds nobody home.
    @ObservationIgnored private var round = 0
    /// Heard before the microphone changed, or before the recogniser gave up. A sentence is never cut in half.
    @ObservationIgnored private var kept = ""
    @ObservationIgnored private var again = 0
    @ObservationIgnored private var watcher: NSObjectProtocol?
    /// Names it may well hear. They only lean its ear.
    @ObservationIgnored public var hints: [String] = []
    /// What's open first, then the rest, each once, and no more than the recogniser takes.
    public nonisolated static func hints(open: [String], all: [String]) -> [String] {
        var seen: Set<String> = []
        return Array((["Perch"] + open + all).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }.prefix(100))
    }
    /// What was heard before and what is heard now, as one.
    public nonisolated static func joined(_ kept: String, _ now: String) -> String { [kept, now].filter { !$0.isEmpty }.joined(separator: " ") }

    public init() {}
    /// For pictures: looks like it hears this.
    public init(showing words: String, level: Double) { (self.words, self.level, isOn) = (words, level, true) }

    public static var isAllowed: Bool { SFSpeechRecognizer.authorizationStatus() == .authorized && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }

    /// Asks the first time, then remembers.
    public static func ask() async -> Bool {
        guard await AVCaptureDevice.requestAccess(for: .audio) else { return false }
        if SFSpeechRecognizer.authorizationStatus() == .authorized { return true }
        return await withCheckedContinuation { done in SFSpeechRecognizer.requestAuthorization { status in done.resume(returning: status == .authorized) } }
    }

    public func start() async {
        round += 1
        let mine = round
        (words, level, trouble, isFinal, isOn, isRefused, kept, again) = ("", 0, nil, false, true, false, "", 0)
        guard await Self.ask() else { return fail("Perch needs the microphone and speech recognition. Both are in Settings, under Privacy.", mine) }
        // They may have let go while macOS was asking.
        guard mine == round else { return }
        open(mine)
    }
    /// Another microphone, or a recogniser that stopped by itself: go on listening, and keep the words so far.
    private func reopen(_ mine: Int) {
        guard mine == round, isOn, !isEnding, again < 4 else { return }
        again += 1
        (kept, isFinal) = (words, false)
        quiet()
        request?.endAudio()
        task?.cancel()
        round += 1
        open(round)
    }
    private func open(_ mine: Int) {
        guard let hearing = SFSpeechRecognizer(locale: .current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US")), hearing.isAvailable else { return fail("Speech isn't ready yet. Try again in a moment.", mine) }
        guard hearing.supportsOnDeviceRecognition else { return fail("This device can't hear \(hearing.locale.identifier) by itself yet. Turn on Dictation for it in Settings, then try again.", mine) }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = false
        request.contextualStrings = hints
        let engine = AVAudioEngine()
        do {
            #if os(iOS)
                if !isGuest {
                    try AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement, options: .duckOthers)
                    try AVAudioSession.sharedInstance().setActive(true)
                }
            #endif
            let format = engine.inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { return fail("No microphone is connected.", mine, isRefused: true) }
            Self.listen(engine.inputNode, format, request) { [weak self] loud in Task { @MainActor in self?.hear(loud, mine) } }
            engine.prepare()
            try engine.start()
        } catch { return fail("The microphone didn't start. \(error.localizedDescription)", mine, isRefused: true) }
        (self.engine, self.request) = (engine, request)
        watcher = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in Task { @MainActor in self?.reopen(mine) } }
        task = Self.follow(hearing, request) { [weak self] text, final in Task { @MainActor in self?.understand(text, final, mine) } }
    }

    /// Stops and gives back everything it heard. Waits a moment for the last word.
    public func finish() async -> String {
        guard isOn else { return "" }
        // The end of the last word is still on its way in from the microphone.
        isEnding = true
        defer { isEnding = false }
        let mine = round
        try? await Task.sleep(for: .milliseconds(100))
        guard mine == round else { return "" }
        quiet()
        request?.endAudio()
        if task != nil { for _ in 0..<24 where !isFinal { try? await Task.sleep(for: .milliseconds(50)) } }
        let heard = words
        cancel()
        return heard.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func cancel() {
        round += 1
        quiet()
        task?.cancel()
        (task, request, isOn, level) = (nil, nil, false, 0)
    }

    private func quiet() {
        if let watcher { NotificationCenter.default.removeObserver(watcher) }
        watcher = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        #if os(iOS)
            if !isGuest { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        #endif
    }
    private func fail(_ words: String, _ mine: Int, isRefused: Bool = false) {
        guard mine == round else { return }
        cancel()
        (trouble, self.isRefused) = (words, isRefused)
    }
    private func hear(_ loud: Double, _ mine: Int) { if mine == round { level = level * 0.6 + loud * 0.4 } }
    private func understand(_ text: String?, _ final: Bool, _ mine: Int) {
        guard mine == round else { return }
        // The last result is sometimes empty. What was already heard stays.
        if let text, !text.isEmpty { words = Self.joined(kept, text) }
        if final { isFinal = true; reopen(mine) }
    }

    // Both of these are called back on audio threads, so they must not belong to the main one.
    private nonisolated static func listen(_ node: AVAudioInputNode, _ format: AVAudioFormat, _ request: SFSpeechAudioBufferRecognitionRequest, _ loud: @escaping @Sendable (Double) -> Void) {
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
            guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            let count = Int(buffer.frameLength)
            var total: Float = 0
            for index in 0..<count { total += samples[index] * samples[index] }
            let decibels = 20 * log10(max((total / Float(count)).squareRoot(), 0.000_01))
            loud(min(max((Double(decibels) + 52) / 40, 0), 1))
        }
    }
    private nonisolated static func follow(_ hearing: SFSpeechRecognizer, _ request: SFSpeechAudioBufferRecognitionRequest, _ heard: @escaping @Sendable (String?, Bool) -> Void) -> SFSpeechRecognitionTask {
        hearing.recognitionTask(with: request) { result, error in heard(result?.bestTranscription.formattedString, error != nil || result?.isFinal == true) }
    }
}
