// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Hands for a job that works behind your windows. Clicks and keys go straight
//  to one app's window, so your pointer, your front app and your spaces stay
//  where they are. The way events get there is adapted from Atticus (MIT),
//  which learned it from Cua Driver (MIT) and yabai. See NOTICE.

import AppKit
import ApplicationServices
import PerchKit

/// The window a job works in.
struct Target: Equatable {
    let app: NSRunningApplication, window: CGWindowID
    var pid: pid_t { app.processIdentifier }
    /// Where it is now. It may have moved since the last picture.
    var frame: CGRect? {
        ((CGWindowListCopyWindowInfo(.optionIncludingWindow, window) as? [[String: Any]])?.first?[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
    }
}

@MainActor
package enum Reach {
    /// The app's biggest window, or the one whose title has these words.
    static func find(_ name: String, _ title: String = "") async throws -> Target {
        if Apps.running(name) == nil {
            guard let url = Apps.url(name) else { throw Oops("There's no app called \(name).") }
            let quiet = NSWorkspace.OpenConfiguration()
            quiet.activates = false
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: quiet)
        }
        for _ in 0..<40 {
            if let app = Apps.running(name), let window = windows(app.processIdentifier, title).first { return Target(app: app, window: window) }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw Oops(title.isEmpty ? "\(name) has no window open." : "\(name) has no window called “\(title)”.")
    }
    private static func windows(_ pid: pid_t, _ title: String) -> [CGWindowID] {
        let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let found = list.compactMap { one -> (CGWindowID, Bool, CGFloat)? in
            guard one[kCGWindowOwnerPID as String] as? pid_t == pid, one[kCGWindowLayer as String] as? Int == 0, let id = one[kCGWindowNumber as String] as? CGWindowID,
                  let box = (one[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }), box.width > 160, box.height > 90 else { return nil }
            if !title.isEmpty, !(one[kCGWindowName as String] as? String ?? "").localizedCaseInsensitiveContains(title) { return nil }
            return (id, one[kCGWindowIsOnscreen as String] as? Bool ?? false, box.width * box.height)
        }
        return found.sorted { ($0.1 ? 1 : 0, $0.2) > ($1.1 ? 1 : 0, $1.2) }.map(\.0)
    }

    // MARK: Opening up browsers

    /// Browsers and Electron apps keep quiet about what's inside until somebody asks. Until they talk,
    /// nobody can tell a Send button from a picture, so `danger` treats every spot in them as one.
    private static var opened: [pid_t: Bool] = [:], blind: Set<pid_t> = []
    static func open(_ app: NSRunningApplication?, _ window: CGRect? = nil) async {
        guard let app, isBrowser(app) else { return }
        let pid = app.processIdentifier, root = AXUIElementCreateApplication(pid), key = "AXEnhancedUserInterface"
        AXUIElementSetMessagingTimeout(root, 1)
        AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        if opened[pid] == nil { opened[pid] = value(root, key) as? Bool ?? false; AXUIElementSetAttributeValue(root, key as CFString, kCFBooleanTrue) }
        let frame = window ?? element(root, kAXFocusedWindowAttribute).flatMap(box)
        blind.insert(pid)
        for _ in 0..<30 {
            var found: AXUIElement?
            if let frame, AXUIElementCopyElementAtPosition(root, Float(frame.midX), Float(frame.midY), &found) == .success, isWeb(found) { blind.remove(pid); return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
    /// Talking makes them slower, so they can stop once no job runs.
    static func rest() {
        for (pid, was) in opened where !was { AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), "AXEnhancedUserInterface" as CFString, kCFBooleanFalse) }
        (opened, blind) = ([:], [])
    }
    /// Chrome, everything made from it, and Electron: they all carry the same little helper.
    private static func isBrowser(_ app: NSRunningApplication) -> Bool {
        guard let folder = app.bundleURL?.appending(path: "Contents/Frameworks"), let inside = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return false }
        return inside.contains { $0.hasSuffix(" Framework.framework") && FileManager.default.fileExists(atPath: folder.appending(path: "\($0)/Helpers/chrome_crashpad_handler").path) }
    }
    private static func box(_ element: AXUIElement) -> CGRect? {
        var place = CGPoint.zero, size = CGSize.zero
        guard let at = value(element, kAXPositionAttribute), let big = value(element, kAXSizeAttribute), CFGetTypeID(at) == AXValueGetTypeID(), CFGetTypeID(big) == AXValueGetTypeID(),
              AXValueGetValue(at as! AXValue, .cgPoint, &place), AXValueGetValue(big as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: place, size: size)
    }

    // MARK: What's there

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var found: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &found) == .success ? found : nil
    }
    private static func element(_ from: AXUIElement, _ name: String) -> AXUIElement? { value(from, name).flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil } }
    private static func role(_ element: AXUIElement) -> String { value(element, kAXRoleAttribute) as? String ?? "" }
    /// The thing at a spot. With a target, only in that app, whatever lies on top.
    private static func thing(at spot: CGPoint, _ target: Target?) -> AXUIElement? {
        let root = target.map { AXUIElementCreateApplication($0.pid) } ?? AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(root, 1)
        var found: AXUIElement?
        return AXUIElementCopyElementAtPosition(root, Float(spot.x), Float(spot.y), &found) == .success ? found : nil
    }
    private static func focused(_ target: Target?) -> AXUIElement? {
        guard let pid = target?.pid ?? NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        return element(app, kAXFocusedUIElementAttribute)
    }
    private static func isWeb(_ start: AXUIElement?) -> Bool {
        var item = start
        for _ in 0..<64 { guard let one = item else { return false }; if role(one) == "AXWebArea" { return true }; item = element(one, kAXParentAttribute) }
        return false
    }

    // MARK: What needs a yes

    /// The words on a button that sends, buys or deletes, or nil when pressing it is harmless.
    static func danger(at spot: CGPoint, _ target: Target?) -> String? {
        if let pid = (target?.app ?? NSWorkspace.shared.frontmostApplication)?.processIdentifier, blind.contains(pid) { return "this" }
        return danger(on: thing(at: spot, target))
    }
    /// Space and Return press whatever button has the keyboard.
    static func danger(focused target: Target?) -> String? { danger(on: focused(target)) }
    private static func danger(on start: AXUIElement?) -> String? {
        var item = start
        // A click often lands on the label inside the button.
        for _ in 0..<4 {
            guard let one = item else { return nil }
            // A page's or a window's title, or what somebody wrote in a box, isn't a button.
            if ["AXWindow", "AXWebArea", kAXTextAreaRole, kAXTextFieldRole].contains(role(one)) { return nil }
            for name in [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute] { if let words = value(one, name) as? String, isDanger(words) { return words } }
            if ["AXButton", "AXLink", "AXMenuItem"].contains(role(one)) { return nil }
            item = element(one, kAXParentAttribute)
        }
        return nil
    }
    package nonisolated static func isDanger(_ words: String) -> Bool {
        guard words.count < 60 else { return false }
        let words = words.lowercased()
        if words.firstMatch(of: #/^\W*(send|post|publish|tweet|reply|buy|pay|purchase|order|place (your |an )?order|check ?out|subscribe|book|donate|transfer|delete|remove|erase|discard|empty|submit|confirm|sign(?! (in|up|out|on))|agree|merge|deploy|move to (the )?(trash|bin)|install|uninstall|reset|allow)\b/#) != nil { return true }
        // The same few in the languages most Macs speak after English.
        return words.firstMatch(of: #/^\W*(senden|löschen|kaufen|bezahlen|veröffentlichen|envoyer|supprimer|acheter|payer|publier|enviar|eliminar|borrar|comprar|pagar|publicar|excluir|invia|elimina|acquista|paga|pubblica|verzenden|verwijderen|kopen|betalen)\b/#) != nil
    }
    /// Words that throw something away. A yes to "Send it?" is no yes to these.
    private nonisolated static func destroys(_ words: String) -> Bool { words.lowercased().contains(#/\b(delete|remove|erase|discard|empty|trash|bin|reset|uninstall|löschen|supprimer|eliminar|borrar|excluir|elimina|verwijderen)\b/#) }
    /// Whether the yes to a job's own question covers what it presses next.
    package nonisolated static func covers(_ question: String, _ age: TimeInterval, isSameWindow: Bool, _ pressing: String) -> Bool {
        isSameWindow && age < 120 && (!destroys(pressing) || destroys(question))
    }

    /// Places where words are commands. The sandbox around a job's own commands doesn't reach in there.
    package nonisolated static func runs(_ app: String?) -> Bool {
        ["com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.mitchellh.ghostty", "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm", "co.zeit.hyper", "org.tabby", "com.apple.ScriptEditor2"].contains(app)
    }
    static func runs(_ target: Target?) -> Bool { runs((target?.app ?? NSWorkspace.shared.frontmostApplication)?.bundleIdentifier) }
    /// Keys that can start something in a terminal: Return, and every shortcut but the one that stops.
    package nonisolated static func starts(_ key: String, with: [String]) -> Bool {
        let with = Set(with.map { $0.lowercased() }), key = key.lowercased()
        if with.isDisjoint(with: ["cmd", "command", "ctrl", "control"]) { return ["return", "enter"].contains(key) }
        return !(key == "c" && with.isDisjoint(with: ["cmd", "command"]))
    }

    /// Perch's own windows on the whole screen. A job that clicked there could give itself a yes.
    package nonisolated static func isOurs(_ spot: CGPoint, _ windows: [CGRect]) -> Bool { windows.contains { $0.contains(spot) } }
    static func isOurs(_ spot: CGPoint) -> Bool { isOurs(spot, Island.shared.places) }
    /// Return sends in chat apps and in most boxes on a web page, and ⌘Return sends nearly everywhere.
    static func sends(_ target: Target?, with: [String]) -> Bool {
        if with.contains(where: { ["cmd", "command"].contains($0.lowercased()) }) { return true }
        guard let app = target?.app ?? NSWorkspace.shared.frontmostApplication else { return false }
        let kind = app.bundleURL.flatMap { Bundle(url: $0)?.infoDictionary?["LSApplicationCategoryType"] as? String } ?? ""
        if kind.contains("social") || ["com.apple.MobileSMS", "com.tinyspeck.slackmacgap", "com.microsoft.teams2", "com.hnc.Discord"].contains(app.bundleIdentifier) { return true }
        let box = focused(target)
        return blind.contains(app.processIdentifier) || box.map { role($0) == kAXTextAreaRole } == true && isWeb(box)
    }

    /// ⌘Delete throws a file away, unless somebody is writing.
    static func throwsAway(_ target: Target?, with: [String]) -> Bool {
        with.contains { ["cmd", "command"].contains($0.lowercased()) } && !(focused(target).map { boxes.contains(role($0)) } ?? false)
    }

    // MARK: Acting

    /// The text box of the last click. Some apps won't say where the cursor is while they're behind.
    private static var touched: [pid_t: AXUIElement] = [:]
    private static let boxes = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField"]

    static func click(_ spot: CGPoint, _ target: Target, right: Bool, count: Int) async {
        let hit = thing(at: spot, target), written = hit.flatMap { boxes.contains(role($0)) ? $0 : nil }
        touched[target.pid] = written
        defer { if !right, let written, isWeb(written) { AXUIElementSetAttributeValue(written, kAXFocusedAttribute as CFString, kCFBooleanTrue) } }
        if !right, count == 1, let thing = hit, !isWeb(thing) {
            // A real button can be pressed without any mouse at all.
            var item: AXUIElement? = thing
            for _ in 0..<3 {
                guard let one = item else { break }
                if ["AXButton", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton", "AXDisclosureTriangle"].contains(role(one)) { if AXUIElementPerformAction(one, kAXPressAction as CFString) == .success { return }; break }
                item = element(one, kAXParentAttribute)
            }
            if written != nil { AXUIElementSetAttributeValue(thing, kAXFocusedAttribute as CFString, kCFBooleanTrue) }
        }
        let source = CGEventSource(stateID: .hidSystemState), gesture = Int64(DispatchTime.now().uptimeNanoseconds % 1_000_000_000)
        func post(_ kind: CGEventType, _ place: CGPoint, _ phase: Int64, _ clicks: Int64, _ wait: Int) async {
            guard let event = CGEvent(mouseEventSource: source, mouseType: kind, mouseCursorPosition: place, mouseButton: right ? .right : .left) else { return }
            // Which part of the click this is, how many clicks, which button, what kind, and one number for the whole of it.
            deliver(event, at: place, target, [0: phase, 1: clicks, 3: right ? 1 : 0, 7: 3, 58: gesture])
            try? await Task.sleep(for: .milliseconds(wait))
        }
        await wake(target, true)
        // Moving there first makes the window look under the pointer. The click far outside is what Chrome waits for.
        await post(.mouseMoved, spot, 2, 0, 15)
        if !right { let away = CGPoint(x: -1, y: -1); await post(.leftMouseDown, away, 1, 1, 1); await post(.leftMouseUp, away, 2, 1, 100) }
        for turn in 1...min(max(count, 1), 3) {
            await post(right ? .rightMouseDown : .leftMouseDown, spot, 3, Int64(turn), 20)
            await post(right ? .rightMouseUp : .leftMouseUp, spot, 3, Int64(turn), 60)
        }
        await wake(target, false)
    }
    static func scroll(_ spot: CGPoint, _ target: Target, down: Double) async {
        if let move = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: spot, mouseButton: .left) { deliver(move, at: spot, target) }
        try? await Task.sleep(for: .milliseconds(12))
        if let turn = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(clamping: Int(-down)), wheel2: 0, wheel3: 0) { deliver(turn, at: spot, target) }
    }
    static func type(_ text: String, _ target: Target) async throws {
        var box = focused(target)
        if box.map({ boxes.contains(role($0)) && !isElsewhere($0, target) }) != true { box = touched[target.pid] ?? box }
        // The same app, but the window somebody else is writing in.
        if let box, isElsewhere(box, target) { throw Oops("Another window of that app has the keyboard. Click the box in yours first.") }
        let web = isWeb(box) || blind.contains(target.pid)
        // Most Mac apps take the words in one piece, right where the cursor is.
        if let box, !web, boxes.contains(role(box)) {
            let before = value(box, kAXValueAttribute) as? String
            if AXUIElementSetAttributeValue(box, kAXSelectedTextAttribute as CFString, text as CFString) == .success, value(box, kAXValueAttribute) as? String != before { return }
        }
        let before = box.flatMap { value($0, kAXValueAttribute) as? String }
        for (index, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            if index > 0 { try press("return", target) }
            for piece in Hands.pieces(line) {
                for down in [true, false] {
                    guard let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down) else { continue }
                    event.flags = []
                    event.keyboardSetUnicodeString(stringLength: piece.count, unicodeString: piece)
                    key(event, target, web: web)
                }
                try await Task.sleep(for: .milliseconds(8))
            }
        }
        // Did it land? If the page ignored the keys, put the words in the box itself.
        guard !text.isEmpty, web, let box, let before, boxes.contains(role(box)), value(box, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole else { return }
        func landed() async -> Bool {
            for _ in 0..<10 { if value(box, kAXValueAttribute) as? String != before { return true }; try? await Task.sleep(for: .milliseconds(100)) }
            return false
        }
        if await landed() { return }
        var place = CFRange(location: (before as NSString).length, length: 0)
        if let range = value(box, kAXSelectedTextRangeAttribute), CFGetTypeID(range) == AXValueGetTypeID() { AXValueGetValue(range as! AXValue, .cfRange, &place) }
        AXUIElementSetAttributeValue(box, kAXValueAttribute as CFString, splice(text, into: before, at: place.location, place.length) as CFString)
        if await !landed() { throw Oops("The words didn't arrive in the box. Look again before trying another way.") }
    }
    /// Puts words where the cursor is, over what's selected.
    package nonisolated static func splice(_ text: String, into all: String, at: Int, _ length: Int) -> String {
        let whole = all as NSString
        guard at >= 0, length >= 0, at <= whole.length, length <= whole.length - at else { return all + text }
        return whole.replacingCharacters(in: NSRange(location: at, length: length), with: text)
    }
    /// Only when it's sure: a sheet or a small panel belongs to the window it came from.
    private static func isElsewhere(_ box: AXUIElement, _ target: Target) -> Bool {
        guard let window = element(box, kAXWindowAttribute), value(window, kAXSubroleAttribute) as? String == kAXStandardWindowSubrole, let id = Traces.id(of: window) else { return false }
        return id != target.window
    }
    static func press(_ name: String, with: [String] = [], _ target: Target) throws {
        let (code, flags) = try Hands.key(name, with), web = !flags.contains(.maskCommand) && (blind.contains(target.pid) || isWeb(focused(target)))
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: CGEventSource(stateID: .privateState), virtualKey: code, keyDown: down) else { continue }
            event.flags = flags
            key(event, target, web: web)
        }
    }

    // MARK: Getting an event to a window that isn't in front

    private static let place = Private.call("SkyLight", "CGEventSetWindowLocation", as: (@convention(c) (CGEvent, CGPoint) -> Void).self)
    private static let post = Private.call("SkyLight", "SLEventPostToPid", as: (@convention(c) (pid_t, CGEvent) -> Void).self)
    private static let vouch = Private.call("SkyLight", "SLEventSetAuthenticationMessage", as: (@convention(c) (CGEvent, AnyObject) -> Void).self)
    private static let record = Private.call("SkyLight", "SLPSPostEventRecordTo", as: (@convention(c) (UnsafeRawPointer, UnsafeRawPointer) -> Int32).self)
    private static let serial: (@convention(c) (pid_t, UnsafeMutableRawPointer) -> Int32)? = {
        guard let library = dlopen("/System/Library/Frameworks/ApplicationServices.framework/Frameworks/HIServices.framework/HIServices", RTLD_LAZY), let found = dlsym(library, "GetProcessForPID") else { return nil }
        return unsafeBitCast(found, to: (@convention(c) (pid_t, UnsafeMutableRawPointer) -> Int32).self)
    }()

    private static func deliver(_ event: CGEvent, at spot: CGPoint, _ target: Target, _ fields: [UInt32: Int64] = [:]) {
        event.flags = []
        event.location = spot
        place?(event, spot)
        let id = Int64(target.window)
        // Which app and which window it's for.
        for (field, value) in fields.merging([40: Int64(target.pid), 51: id, 91: id, 92: id], uniquingKeysWith: { $1 }) { if let field = CGEventField(rawValue: field) { event.setIntegerValueField(field, value: value) } }
        if let post { post(target.pid, event) } else { event.postToPid(target.pid) }
    }
    /// Web pages in Chrome and Electron only believe keys that macOS vouches for.
    private static func key(_ event: CGEvent, _ target: Target, web: Bool) {
        let make = NSSelectorFromString("messageWithEventRecord:pid:version:")
        guard web, let post, let vouch, let kind: AnyClass = NSClassFromString("SLSEventAuthenticationMessage"), (kind as AnyObject).responds(to: make), let method = (kind as AnyObject).method(for: make),
              let inside = Unmanaged.passUnretained(event).toOpaque().load(fromByteOffset: 24, as: UnsafeMutableRawPointer?.self),
              let message = unsafeBitCast(method, to: (@convention(c) (AnyClass, Selector, UnsafeMutableRawPointer, Int32, UInt32) -> Unmanaged<AnyObject>?).self)(kind, make, inside, target.pid, 0)?.takeUnretainedValue()
        else { return event.postToPid(target.pid) }
        vouch(event, message)
        post(target.pid, event)
    }
    /// A window only listens to clicks while its app thinks it's the one in use. This says so, without bringing it forward.
    private static func wake(_ target: Target, _ on: Bool) async {
        guard !target.app.isActive, let record, let serial else { return }
        var number: [UInt32] = [0, 0], note = [UInt8](repeating: 0, count: 0xF8)
        guard serial(target.pid, &number) == 0 else { return }
        (note[0x04], note[0x08], note[0x8A]) = (0xF8, 0x0D, on ? 1 : 2)
        withUnsafeBytes(of: target.window.littleEndian) { note.replaceSubrange(0x3C..<0x40, with: $0) }
        if !on { try? await Task.sleep(for: .milliseconds(50)) }
        _ = number.withUnsafeBytes { to in note.withUnsafeBytes { record(to.baseAddress!, $0.baseAddress!) } }
        if on { try? await Task.sleep(for: .milliseconds(50)) }
    }
}
