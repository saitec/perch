// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Does things: apps, windows, the pointer and the keyboard. Each action says
//  what happened in one short sentence, or throws one that says why not.

import AppKit
import ApplicationServices
import PerchKit

struct Oops: LocalizedError {
    let words: String
    init(_ words: String) { self.words = words }
    var errorDescription: String? { words }
}

// MARK: - Apps

@MainActor
enum Apps {
    private static let nicknames = [
        "chrome": "google chrome", "vscode": "visual studio code", "vs code": "visual studio code", "code": "visual studio code", "settings": "system settings",
        "preferences": "system settings", "system preferences": "system settings", "word": "microsoft word", "excel": "microsoft excel", "powerpoint": "microsoft powerpoint",
        "teams": "microsoft teams", "zoom": "zoom.us", "files": "finder", "iterm": "iterm2", "facetime": "facetime", "browser": "safari",
    ]
    private static var known: [String: URL] = [:]
    private static var looked = Date.distantPast

    /// Every app by its lower-case name. Looked up again once a minute at most.
    static var all: [String: URL] {
        guard Date.now.timeIntervalSince(looked) > 60 else { return known }
        looked = .now
        known = [:]
        let home = NSHomeDirectory()
        for folder in ["/System/Applications", "/System/Applications/Utilities", "/Applications", "/Applications/Utilities", "\(home)/Applications", "\(home)/Applications/Chrome Apps.localized"] {
            for file in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] where file.hasSuffix(".app") {
                known[String(file.dropLast(4)).lowercased()] = URL(fileURLWithPath: folder).appendingPathComponent(file)
            }
        }
        known["finder"] = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
        if known["safari"] == nil { known["safari"] = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari") }
        return known
    }

    /// "chrome" is Google Chrome. Nil when nothing on this Mac fits.
    static func name(_ said: String) -> String? { url(said).map { $0.deletingPathExtension().lastPathComponent } }

    static func url(_ said: String) -> URL? {
        let said = said.lowercased(), all = all
        if let exact = all[said] ?? nicknames[said].flatMap({ all[$0] }) { return exact }
        guard said.count >= 3 else { return nil }
        // One whole word of the name is enough, when only one app has it.
        let close = all.filter { $0.key.split(separator: " ").contains(Substring(said)) || $0.key.replacingOccurrences(of: " ", with: "") == said.replacingOccurrences(of: " ", with: "") }
        return close.count == 1 ? close.first?.value : nil
    }
    static func running(_ said: String) -> NSRunningApplication? {
        let place = url(said)?.standardizedFileURL
        return NSWorkspace.shared.runningApplications.first { $0.activationPolicy == .regular && ($0.bundleURL?.standardizedFileURL == place && place != nil || $0.localizedName?.lowercased() == said.lowercased()) }
    }
    static var open: [String] {
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.localizedName).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
}

// MARK: - Actions

@MainActor
enum Hands {
    static var isAllowed: Bool { AXIsProcessTrusted() }
    /// Shows macOS's own question, which leads to the right page in Settings.
    static func ask() { AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) }
    private static func needAccess() throws { if !isAllowed { ask(); throw Oops("Perch needs Accessibility to do that. It's in Settings, under Privacy & Security.") } }

    static func run(_ action: Action) async throws -> String {
        switch action {
        case .open(let what): return try await open(what)
        case .quit(let name):
            guard let app = Apps.running(name) else { return "\(name) isn't open." }
            app.terminate()
            return "Quit \(app.localizedName ?? name)."
        case .hide(let name):
            guard let app = Apps.running(name) else { return "\(name) isn't open." }
            app.hide()
            return "Hid \(app.localizedName ?? name)."
        case .place(let places): return try await arrange(places)
        case .volume(let level):
            guard let now = Dials.volume else { throw Oops("This speaker sets its own volume. Use its remote.") }
            Dials.volume = level.from(now)
            if Dials.muted, level.from(now) > 0 { Dials.muted = false }
            return "Volume at \(percent(level.from(now)))."
        case .brightness(let level):
            guard let now = Dials.brightness else { throw Oops("Only the Mac's own screen can be changed, and it's off.") }
            Dials.brightness = level.from(now)
            return "Brightness at \(percent(level.from(now)))."
        case .mute(let on):
            guard Dials.canMute else { throw Oops("This speaker can't be muted from the Mac.") }
            Dials.muted = on ?? !Dials.muted
            return Dials.muted ? "Muted." : "Sound is on."
        case .dark(let on):
            Dials.dark = on ?? !Dials.dark
            return (on ?? Dials.dark) ? "Dark mode is on." : "Light mode is on."
        case .awake(let on):
            Dials.awake = on ?? !Dials.awake
            return Dials.awake ? "I'll keep the Mac awake." : "The Mac can sleep again."
        case .playPause: try Music.shared.press(.playPause); return "Done."
        case .play: try Music.shared.play(true); return "Playing."
        case .pause: try Music.shared.play(false); return "Paused."
        case .next: try Music.shared.press(.next); return "Next one."
        case .previous: try Music.shared.press(.previous); return "Back one."
        case .lock:
            guard Private.lock?() == 0 else { throw Oops("This Mac wouldn't lock. Press ⌃⌘Q instead.") }
            return "Locked."
        case .sleep: try shell("/usr/bin/pmset", ["sleepnow"]); return "Good night."
        case .screenOff: try shell("/usr/bin/pmset", ["displaysleepnow"]); return "Screen off."
        case .screenshot:
            guard Eyes.isAllowed else { Eyes.ask(); throw Oops("Perch needs Screen Recording for that. It's in Settings, under Privacy & Security.") }
            let name = "Screenshot \(Date.now.formatted(.iso8601.year().month().day())) at \(Date.now.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute().second()).replacingOccurrences(of: ":", with: ".")).png"
            try shell("/usr/sbin/screencapture", ["-x", NSHomeDirectory() + "/Desktop/" + name])
            return "Saved to your Desktop."
        case .showDesktop:
            guard let dock = Private.dock else { throw Oops("macOS doesn't let Perch do that anymore.") }
            dock("com.apple.showdesktop.awake" as CFString, 0)
            return "Here's your desktop."
        case .emptyTrash:
            try await script("tell application \"Finder\" to empty trash")
            return "The Trash is empty."
        case .search(let words):
            NSWorkspace.shared.open(search(words))
            return "Searching for \(words)."
        case .timer(let seconds):
            Clock.shared.start(seconds)
            return "\(Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))), starting now."
        case .stopTimer:
            let had = Clock.shared.ends != nil
            Clock.shared.stop()
            return had ? "Timer stopped." : "No timer is running."
        }
    }
    static func search(_ words: String) -> URL { URL(string: "https://www.google.com/search")!.appending(queryItems: [.init(name: "q", value: words)]) }
    private static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }

    private static func open(_ what: String) async throws -> String {
        if let url = Apps.url(what) {
            let settings = NSWorkspace.OpenConfiguration()
            settings.activates = true
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: settings)
            return "\(url.deletingPathExtension().lastPathComponent) is open."
        }
        if let link = URL(string: what), let scheme = link.scheme?.lowercased() {
            // Only links that show something. Others can make an app act on its own.
            guard ["http", "https", "spotify", "music", "mailto", "maps", "x-apple.systempreferences"].contains(scheme) else { throw Oops("Perch doesn't open \(scheme) links.") }
            guard NSWorkspace.shared.open(link) else { throw Oops("Nothing on this Mac opens that link.") }
            return "Opened \(link.host()?.replacingOccurrences(of: "www.", with: "") ?? "it")."
        }
        let path = (what as NSString).expandingTildeInPath
        guard path.hasPrefix("/"), FileManager.default.fileExists(atPath: path) else { throw Oops("There's no \(what) on this Mac.") }
        let file = URL(fileURLWithPath: path), kind = try? file.resourceValues(forKeys: [.isExecutableKey, .isDirectoryKey])
        // Opening a program runs it. Show it instead.
        if kind?.isExecutable == true, kind?.isDirectory == false { NSWorkspace.shared.activateFileViewerSelecting([file]); return "Here it is in Finder." }
        NSWorkspace.shared.open(file)
        return "Opened \(file.lastPathComponent)."
    }

    static func shell(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        (process.executableURL, process.arguments) = (URL(fileURLWithPath: tool), arguments)
        try process.run()
    }
    /// In a program of its own: the first time, macOS asks whether Perch may, and Perch must not freeze meanwhile.
    @discardableResult
    static func script(_ words: String) async throws -> String {
        let process = Process(), out = Pipe(), wrong = Pipe()
        (process.executableURL, process.arguments, process.standardOutput, process.standardError) = (URL(fileURLWithPath: "/usr/bin/osascript"), ["-e", words], out, wrong)
        try process.run()
        let limit = Task { try await Task.sleep(for: .seconds(15)); process.terminate() }
        let (said, trouble) = await Task.detached { (out.fileHandleForReading.readDataToEndOfFile(), wrong.fileHandleForReading.readDataToEndOfFile()) }.value
        limit.cancel()
        process.waitUntilExit()
        if process.terminationReason == .uncaughtSignal { throw Oops("Allow it on your Mac") }
        guard process.terminationStatus == 0 else {
            let words = String(decoding: trouble, as: UTF8.self)
            throw Oops(words.contains("-1743") ? "Perch may not do that yet. It's in Settings, under Privacy & Security, Automation." : "That didn't work.")
        }
        return String(decoding: said, as: UTF8.self)
    }

    // MARK: Windows

    private static func arrange(_ places: [Placement]) async throws -> String {
        try needAccess()
        var words: [String] = []
        for place in places {
            var app = place.app.flatMap(Apps.running) ?? (place.app == nil ? NSWorkspace.shared.frontmostApplication : nil)
            if app == nil, let name = place.app { _ = try await open(name); app = Apps.running(name) }
            guard let app else { throw Oops("\(place.app ?? "That app") didn't open.") }
            if app.isHidden { app.unhide() }
            let element = AXUIElementCreateApplication(app.processIdentifier)
            var window = front(element)
            // A fresh app takes a moment to show its first window.
            for _ in 0..<30 where window == nil { try await Task.sleep(for: .milliseconds(100)); window = front(element) }
            guard let window else { throw Oops("\(app.localizedName ?? "That app") has no window to move.") }
            let screen = screen(place.display, now: frame(window)), free = flipped(screen.visibleFrame), part = place.spot.part
            put(window, CGRect(x: free.minX + free.width * part.minX, y: free.minY + free.height * part.minY, width: free.width * part.width, height: free.height * part.height))
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            if place.app != nil { app.activate() }
            words.append("\(app.localizedName ?? "It") is \(place.spot.words)\(place.display.map { $0 == .big ? ", on the big screen" : ", on the laptop" } ?? "")")
        }
        return words.joined(separator: ". ") + "."
    }
    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var found: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &found) == .success ? found : nil
    }
    private static func front(_ app: AXUIElement) -> AXUIElement? {
        for name in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] { if let window = value(app, name), CFGetTypeID(window) == AXUIElementGetTypeID() { return (window as! AXUIElement) } }
        guard let first = (value(app, kAXWindowsAttribute) as? [AXUIElement])?.first else { return nil }
        AXUIElementSetAttributeValue(first, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        return first
    }
    private static func frame(_ window: AXUIElement) -> CGRect {
        var spot = CGPoint.zero, size = CGSize.zero
        if let raw = value(window, kAXPositionAttribute), CFGetTypeID(raw) == AXValueGetTypeID() { AXValueGetValue(raw as! AXValue, .cgPoint, &spot) }
        if let raw = value(window, kAXSizeAttribute), CFGetTypeID(raw) == AXValueGetTypeID() { AXValueGetValue(raw as! AXValue, .cgSize, &size) }
        return CGRect(origin: spot, size: size)
    }
    private static func put(_ window: AXUIElement, _ frame: CGRect) {
        AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanFalse)
        var spot = frame.origin, size = frame.size
        guard let where_ = AXValueCreate(.cgPoint, &spot), let big = AXValueCreate(.cgSize, &size) else { return }
        // Size, place, size: a window coming from a smaller screen is held back the first time.
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, big)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, where_)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, big)
    }
    private static func id(_ screen: NSScreen) -> CGDirectDisplayID { screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0 }
    private static func screen(_ wanted: Display?, now: CGRect) -> NSScreen {
        let screens = NSScreen.screens, own = screens.first { CGDisplayIsBuiltin(id($0)) != 0 }
        let others = screens.filter { $0 != own }.sorted { $0.frame.width * $0.frame.height > $1.frame.width * $1.frame.height }
        switch wanted {
        case .laptop: if let own { return own }
        case .big: if let big = others.first { return big }
        case nil: break
        }
        let middle = CGPoint(x: now.midX, y: now.midY)
        return screens.first { flipped($0.frame).contains(middle) } ?? NSScreen.main ?? screens[0]
    }
    /// AppKit counts up from the bottom of the first screen, windows count down from its top.
    static func flipped(_ rect: CGRect) -> CGRect { CGRect(x: rect.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - rect.maxY, width: rect.width, height: rect.height) }

    /// What's open and where, for Claude.
    static func windows() -> String {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let lines = list.compactMap { window -> String? in
            guard window[kCGWindowLayer as String] as? Int == 0, let app = window[kCGWindowOwnerName as String] as? String, let bounds = window[kCGWindowBounds as String] as? [String: Double] else { return nil }
            let title = window[kCGWindowName as String] as? String ?? ""
            return "\(app)\(title.isEmpty ? "" : " “\(title)”"): x \(Int(bounds["X"] ?? 0)), y \(Int(bounds["Y"] ?? 0)), \(Int(bounds["Width"] ?? 0))×\(Int(bounds["Height"] ?? 0))"
        }
        let screens = NSScreen.screens.map { screen in "\(screen.localizedName): \(Int(screen.frame.width))×\(Int(screen.frame.height))\(CGDisplayIsBuiltin(id(screen)) != 0 ? " (laptop)" : "")" }
        return "Screens: \(screens.joined(separator: "; "))\nIn front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "nothing")\nWindows, front to back:\n\(lines.joined(separator: "\n"))"
    }

    // MARK: Pointer and keyboard

    private static var isHolding = false
    private static var pointer: CGPoint { CGEvent(source: nil)?.location ?? .zero }
    /// What to hold down. Anything else is unknown.
    private static let holds: [String: CGEventFlags] = ["cmd": .maskCommand, "command": .maskCommand, "shift": .maskShift, "opt": .maskAlternate, "option": .maskAlternate, "alt": .maskAlternate, "ctrl": .maskControl, "control": .maskControl, "fn": .maskSecondaryFn]
    private static let keys: [String: CGKeyCode] = [
        "return": 36, "enter": 36, "tab": 48, "space": 49, "delete": 51, "backspace": 51, "escape": 53, "esc": 53, "left": 123, "right": 124, "down": 125, "up": 126,
        "home": 115, "end": 119, "pageup": 116, "pagedown": 121, "forwarddelete": 117, "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111,
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29,
        "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, "`": 50,
    ]

    static func move(to place: CGPoint) {
        // Kept on a screen: outside all of them, macOS loses the pointer.
        let screens = NSScreen.screens.map { flipped($0.frame) }
        var place = place
        if !screens.contains(where: { $0.contains(place) }), let home = screens.first(where: { $0.contains(pointer) }) ?? screens.first {
            place = CGPoint(x: min(max(place.x, home.minX), home.maxX - 1), y: min(max(place.y, home.minY), home.maxY - 1))
        }
        CGEvent(mouseEventSource: nil, mouseType: isHolding ? .leftMouseDragged : .mouseMoved, mouseCursorPosition: place, mouseButton: .left)?.post(tap: .cghidEventTap)
    }
    static func click(right: Bool = false, count: Int = 1, at place: CGPoint? = nil) {
        if let place { move(to: place) }
        let spot = place ?? pointer, button: CGMouseButton = right ? .right : .left
        for turn in 1...min(max(count, 1), 3) {
            for kind in right ? [CGEventType.rightMouseDown, .rightMouseUp] : [.leftMouseDown, .leftMouseUp] {
                let event = CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: spot, mouseButton: button)
                event?.setIntegerValueField(.mouseEventClickState, value: Int64(turn))
                event?.post(tap: .cghidEventTap)
            }
        }
    }
    static func hold(_ down: Bool) {
        guard down != isHolding else { return }
        isHolding = down
        CGEvent(mouseEventSource: nil, mouseType: down ? .leftMouseDown : .leftMouseUp, mouseCursorPosition: pointer, mouseButton: .left)?.post(tap: .cghidEventTap)
    }
    static func scroll(dx: Double, dy: Double) {
        CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(clamping: Int(dy)), wheel2: Int32(clamping: Int(dx)), wheel3: 0)?.post(tap: .cghidEventTap)
    }
    static func touch(_ touch: Touch) throws {
        guard isAllowed else { throw Oops("Turn on Accessibility for Perch on the Mac first.") }
        switch touch {
        case .move(let dx, let dy): move(to: CGPoint(x: pointer.x + dx, y: pointer.y + dy))
        case .scroll(let dx, let dy): scroll(dx: min(max(dx, -2000), 2000), dy: min(max(dy, -2000), 2000))
        case .go(let x, let y):
            let main = CGDisplayBounds(CGMainDisplayID())
            move(to: CGPoint(x: main.minX + main.width * min(max(x, 0), 1), y: main.minY + main.height * min(max(y, 0), 1)))
        case .click(let right, let count): click(right: right, count: count)
        case .hold(let down): hold(down)
        }
    }
    static func type(_ text: String) throws {
        try needAccess()
        for (index, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            if index > 0 { try press("return") }
            for piece in pieces(line) {
                for down in [true, false] {
                    let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
                    event?.flags = []
                    event?.keyboardSetUnicodeString(stringLength: piece.count, unicodeString: piece)
                    event?.post(tap: .cghidEventTap)
                }
            }
        }
    }
    /// macOS takes about twenty letters in one go. Never cut an emoji in half.
    static func pieces(_ line: Substring) -> [[UniChar]] {
        var all: [[UniChar]] = [[]]
        for letter in line {
            let units = Array(String(letter).utf16)
            if all[all.count - 1].count + units.count > 18 { all.append([]) }
            all[all.count - 1] += units
        }
        return all.filter { !$0.isEmpty }
    }
    static func key(_ name: String, _ with: [String]) throws -> (CGKeyCode, CGEventFlags) {
        guard let code = keys[name.lowercased()] else { throw Oops("There's no key called \(name).") }
        var flags = CGEventFlags()
        for name in with { guard let flag = holds[name.lowercased()] else { throw Oops("There's no key called \(name).") }; flags.insert(flag) }
        return (code, flags)
    }
    static func press(_ key: String, with: [String] = []) throws {
        try needAccess()
        let (code, flags) = try Self.key(key, with)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }
}

// MARK: - Timer

@MainActor @Observable
final class Clock {
    static let shared = Clock()
    private(set) var ends: Date?
    private(set) var isRinging = false
    @ObservationIgnored private var wait: Task<Void, Never>?

    func start(_ seconds: Double) {
        stop()
        ends = .now + seconds
        wait = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds), clock: .continuous)
            guard !Task.isCancelled, let self else { return }
            (ends, isRinging) = (nil, true)
            for _ in 0..<8 where !Task.isCancelled && isRinging {
                NSSound(named: "Glass")?.play()
                try? await Task.sleep(for: .seconds(1.5))
            }
            if !Task.isCancelled { isRinging = false }
        }
    }
    func stop() { wait?.cancel(); (ends, isRinging) = (nil, false) }
}
