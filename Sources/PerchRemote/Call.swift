// SPDX-License-Identifier: GPL-3.0-or-later
//
//  iOS may refuse to start the microphone while the phone is locked. A phone call
//  may always have it. So when it's refused, what you say becomes a call that ends
//  with your last word. Nobody is called: it never leaves this phone.

#if os(iOS)
    import AVFoundation
    import CallKit

    @MainActor
    final class Call: NSObject, CXProviderDelegate {
        /// A tap on the frame hangs up, and that means you're done talking.
        var hungUp: () -> Void = {}
        private(set) var isOn = false
        private let desk: CXProvider, control = CXCallController(queue: .main)
        private var id = UUID(), hasSound = false, isRefused = false

        override init() {
            let looks = CXProviderConfiguration()
            (looks.supportsVideo, looks.includesCallsInRecents) = (false, false)
            (looks.maximumCallGroups, looks.maximumCallsPerCallGroup) = (1, 1)
            looks.supportedHandleTypes = [.generic]
            desk = CXProvider(configuration: looks)
            super.init()
            desk.setDelegate(self, queue: .main)
        }

        /// True once iOS has handed over the sound. Four seconds is all it gets.
        func begin() async -> Bool {
            guard !isOn else { return hasSound }
            (id, isOn, hasSound, isRefused) = (UUID(), true, false, false)
            let start = CXStartCallAction(call: id, handle: CXHandle(type: .generic, value: "Your Mac"))
            guard await ask(start) else { isOn = false; return false }
            for _ in 0..<80 where !hasSound && !isRefused && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
            if !hasSound { await end() }
            return hasSound
        }
        /// Comes back when the sound was given back, or after two seconds.
        func end() async {
            guard isOn else { return }
            isOn = false
            if await !ask(CXEndCallAction(call: id)) { desk.reportCall(with: id, endedAt: nil, reason: .failed) }
            for _ in 0..<40 where hasSound { try? await Task.sleep(for: .milliseconds(50)) }
            hasSound = false
        }
        private func ask(_ action: CXAction) async -> Bool {
            await withCheckedContinuation { done in control.request(CXTransaction(action: action)) { @Sendable problem in done.resume(returning: problem == nil) } }
        }
        func close() { isOn = false; desk.invalidate() }

        // All of these come on the main queue, as asked for above.
        nonisolated func providerDidReset(_ provider: CXProvider) { MainActor.assumeIsolated { (hasSound, isRefused) = (false, true); if isOn { isOn = false; hungUp() } } }
        nonisolated func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
            do {
                try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetoothHFP])
                action.fulfill()
                provider.reportOutgoingCall(with: action.callUUID, startedConnectingAt: nil)
                provider.reportOutgoingCall(with: action.callUUID, connectedAt: nil)
            } catch {
                action.fail()
                MainActor.assumeIsolated { isRefused = true }
            }
        }
        nonisolated func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
            action.fulfill()
            MainActor.assumeIsolated { if isOn { isOn = false; hungUp() } }
        }
        nonisolated func provider(_ provider: CXProvider, didActivate session: AVAudioSession) { MainActor.assumeIsolated { hasSound = true } }
        nonisolated func provider(_ provider: CXProvider, didDeactivate session: AVAudioSession) { MainActor.assumeIsolated { hasSound = false } }
    }
#endif
