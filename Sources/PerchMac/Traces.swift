// SPDX-License-Identifier: GPL-3.0-or-later
//
//  What one job left behind: the windows, tabs and apps it opened and the
//  files it made. Only things that appeared while the job was acting, in the
//  apps it was acting on, so nothing of yours is ever counted. Closing goes
//  through each app's own close button, which still asks about unsaved work.
//  Files go to the Trash, and Undo brings them back.

import AppKit
import ApplicationServices
import PerchKit

@MainActor
final class Traces {
    struct Window { let id: CGWindowID, pid: pid_t }
    private var began = Date.now
    /// Another job ran at the same time, so a new file may be the other one's.
    var isShared = false
    private var windows: [CGWindowID: pid_t] = [:], links: [(app: String, address: String)] = []
    private var files: [URL] = [], binned: [(home: URL, bin: URL)] = []
    private var known: Set<CGWindowID> = [], apps: Set<URL> = []
    private let running = Set(NSWorkspace.shared.runningApplications.map(\.processIdentifier))
    private var following: Task<Void, Never>?
    private static var claimed: Set<CGWindowID> = []

    // MARK: While it works

    static func list(_ option: CGWindowListOption = .optionOnScreenOnly) -> [Window] {
        let all = CGWindowListCopyWindowInfo([option, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return all.compactMap { one in
            guard one[kCGWindowLayer as String] as? Int == 0, let id = one[kCGWindowNumber as String] as? CGWindowID, let pid = one[kCGWindowOwnerPID as String] as? pid_t,
                  let box = (one[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }), box.width > 120, box.height > 80 else { return nil }
            return Window(id: id, pid: pid)
        }
    }
    /// Before each act: what's there now isn't the job's.
    func before() {
        if following != nil { look() }
        following?.cancel()
        following = nil
        known = Set(Self.list(.optionAll).map(\.id))
    }
    /// After it: whatever these apps show in the next seconds is.
    func after() {
        following = Task { [weak self] in
            for _ in 0..<20 { self?.look(); try? await Task.sleep(for: .milliseconds(250)); if Task.isCancelled { return } }
            self?.following = nil
        }
    }
    func expect(_ app: URL?) { if let app { apps.insert(app.standardizedFileURL) } }
    /// A link opens a tab in a window that was there already, so the tab is remembered by its address.
    func expect(link: URL) {
        guard ["http", "https"].contains(link.scheme?.lowercased()), let app = NSWorkspace.shared.urlForApplication(toOpen: link) else { return }
        expect(app)
        guard let id = Bundle(url: app)?.bundleIdentifier, Tabs.known.contains(id), let one = NSRunningApplication.runningApplications(withBundleIdentifier: id).first,
              Self.list().contains(where: { $0.pid == one.processIdentifier }) else { return }
        links.append((id, link.absoluteString))
    }
    private func look() {
        for one in Self.list() where !known.contains(one.id) && !Self.claimed.contains(one.id) {
            guard let app = NSRunningApplication(processIdentifier: one.pid)?.bundleURL?.standardizedFileURL, apps.contains(app) else { continue }
            windows[one.id] = one.pid
            Self.claimed.insert(one.id)
        }
    }

    // MARK: When it's done

    func end(named: [String]) {
        look()
        files += (isShared ? named.map { URL(filePath: $0) } : Self.made(since: began)).filter { !files.contains($0) }
    }
    /// The newest things in Perch's folder. A new folder counts as one.
    static func made(since: Date, in folder: URL = Claude.folder) -> [URL] {
        let all = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.creationDateKey, .isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants])
        var found: [URL] = [], seen = 0
        while seen < 3000, let file = all?.nextObject() as? URL {
            seen += 1
            guard let facts = try? file.resourceValues(forKeys: [.creationDateKey, .isDirectoryKey]), let born = facts.creationDate, born >= since else { continue }
            found.append(file)
            if facts.isDirectory == true { all?.skipDescendants() }
        }
        return found
    }
    private var here: [URL] { files.filter { FileManager.default.fileExists(atPath: $0.path) } }
    func mess(_ shown: [Window]) -> Mess? {
        let mess = Mess(windows: shown.filter { windows[$0.id] != nil }.count + links.count, files: here.count, undo: !binned.isEmpty)
        return mess == Mess() ? nil : mess
    }
    /// The apps it left open, for their pictures.
    var icons: [NSImage] {
        let shown = Self.list(), pids = Set(shown.filter { windows[$0.id] != nil }.map(\.pid)), ids = Set(links.map(\.app))
        let open = NSWorkspace.shared.runningApplications.filter { pids.contains($0.processIdentifier) || ids.contains($0.bundleIdentifier ?? "") }
        return open.prefix(4).compactMap(\.icon)
    }

    // MARK: Tidying up

    func tidy(_ what: Tidy) async throws {
        switch what {
        case .windows: try close()
        case .files:
            let going = here
            guard !going.isEmpty else { return }
            let moved = try await NSWorkspace.shared.recycle(going)
            binned += moved.map { (home: $0.key, bin: $0.value) }
        case .undo:
            for one in binned where !FileManager.default.fileExists(atPath: one.home.path) { try FileManager.default.moveItem(at: one.bin, to: one.home) }
            binned = []
        }
    }
    private func close() throws {
        let shown = Self.list(), mine = shown.filter { windows[$0.id] != nil }
        for (pid, all) in Dictionary(grouping: mine, by: \.pid) {
            // An app it started, with nothing in it but the job's windows, goes altogether.
            if !running.contains(pid), !shown.contains(where: { $0.pid == pid && windows[$0.id] == nil }), let app = NSRunningApplication(processIdentifier: pid) { app.terminate(); continue }
            guard Hands.isAllowed else { Hands.ask(); throw Oops("Perch needs Accessibility to close windows. It's in Settings, under Privacy & Security.") }
            for one in all { Self.press(one) }
        }
        let tabs = links
        links = []
        for (app, all) in Dictionary(grouping: tabs, by: \.app) { try Tabs.close(all.map(\.address), in: app) }
        for one in mine { windows[one.id] = nil }
    }
    private static let number: (@convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError)? = dlsym(dlopen(nil, RTLD_LAZY), "_AXUIElementGetWindow").map { unsafeBitCast($0, to: (@convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError).self) }
    private static func press(_ window: Window) {
        let app = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(app, 2)
        var all: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &all) == .success, let elements = all as? [AXUIElement] else { return }
        for one in elements {
            var id = CGWindowID(0), button: CFTypeRef?
            guard number?(one, &id) == .success, id == window.id, AXUIElementCopyAttributeValue(one, kAXCloseButtonAttribute as CFString, &button) == .success, let button, CFGetTypeID(button) == AXUIElementGetTypeID() else { continue }
            AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString)
        }
    }
}

/// Browser tabs, through the browser's own scripting.
@MainActor
package enum Tabs {
    static let known: Set<String> = ["com.apple.Safari", "com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac", "com.vivaldi.Vivaldi"]

    /// Closes one tab for each address, and only if it still shows that page.
    static func close(_ addresses: [String], in app: String) throws {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: app).isEmpty else { return }
        let list = try run("""
        set out to ""
        set gap to ASCII character 9
        tell application id "\(app)"
          repeat with w in windows
            try
              set n to (id of w) as text
              repeat with i from 1 to count of tabs of w
                set out to out & n & gap & i & gap & (URL of tab i of w) & linefeed
              end repeat
            end try
          end repeat
        end tell
        return out
        """)
        var open = list.split(separator: "\n").compactMap { line -> (String, Int, String)? in
            let parts = line.split(separator: "\t", maxSplits: 2).map(String.init)
            return parts.count == 3 ? Int(parts[1]).map { (parts[0], $0, parts[2]) } : nil
        }
        // The last one first, so the numbers of the others stay right.
        var going: [(String, Int)] = []
        for address in addresses { if let at = open.lastIndex(where: { isSame(address, $0.2) }) { going.append((open[at].0, open[at].1)); open.remove(at: at) } }
        for (window, index) in going.sorted(by: { $0.1 > $1.1 }) {
            _ = try run("""
            tell application id "\(app)"
              repeat with w in windows
                if ((id of w) as text) is "\(window)" then close tab \(index) of w
              end repeat
            end tell
            """)
        }
    }
    /// The same page, though the site may have added www, a slash or some extras to the end.
    package static func isSame(_ asked: String, _ shown: String) -> Bool {
        func bare(_ address: String) -> Substring {
            var rest = address.lowercased()[...]
            for start in ["https://", "http://", "www."] where rest.hasPrefix(start) { rest = rest.dropFirst(start.count) }
            while rest.hasSuffix("/") { rest = rest.dropLast() }
            return rest
        }
        let (asked, shown) = (bare(asked), bare(shown))
        guard shown.hasPrefix(asked), !asked.isEmpty else { return false }
        guard let next = shown.dropFirst(asked.count).first(where: { $0 != "/" }) else { return true }
        return "?&#".contains(next)
    }
    private static func run(_ words: String) throws -> String {
        var problem: NSDictionary?
        let answer = NSAppleScript(source: words)?.executeAndReturnError(&problem)
        if problem?[NSAppleScript.errorNumber] as? Int == -1743 { throw Oops("Perch may not close tabs yet. It's in Settings, under Privacy & Security, Automation.") }
        if let problem { throw Oops(problem[NSAppleScript.errorMessage] as? String ?? "The tab didn't close.") }
        return answer?.stringValue ?? ""
    }
}
