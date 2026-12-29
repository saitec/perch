// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    static let turned = Notification.Name("PerchSettingsPage")
    static var door: String { NSHomeDirectory() + "/Library/Application Support/Perch/door" }
    private static var window: NSWindow?
    private var frontDoor: Door?
    private var keys: EventHotKeyRef?

    public func applicationDidFinishLaunching(_ note: Notification) {
        // Two Perches would fight over the notch and the door.
        if let id = Bundle.main.bundleIdentifier, NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 { return NSApp.terminate(nil) }
        NSApp.setActivationPolicy(.accessory)
        menus()
        let door = Door(path: Self.door) { words, caller in
            nonisolated(unsafe) let words = words
            DispatchQueue.main.async { MainActor.assumeIsolated { Brain.shared.knock(words, caller) } }
        }
        door.open()
        frontDoor = door
        shortcut()
        Music.shared.start()
        Island.shared.start()
        Phones.shared.listen = { Island.shared.remote($0) }
        Phones.shared.hearing = { Island.shared.isRemote && Island.shared.isHearing ? Island.shared.ear.words : nil }
        Phones.shared.start()
        if !UserDefaults.standard.bool(forKey: "met") { UserDefaults.standard.set(true, forKey: "met"); Self.settings(.hello) }
    }
    public func applicationWillTerminate(_ note: Notification) { frontDoor?.shut(); Brain.shared.stopAll(); Phones.shared.stop() }
    public func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool { Self.settings(.hello); return false }

    static func settings(_ page: Page) {
        if window == nil {
            let new = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(page)))
            new.title = "Perch"
            new.styleMask = [.titled, .closable, .miniaturizable]
            new.isReleasedWhenClosed = false
            new.center()
            window = new
        }
        NotificationCenter.default.post(name: turned, object: page)
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// Without a menu, ⌘C, ⌘V and ⌘W don't work in any window.
    private func menus() {
        let bar = NSMenu(), app = NSMenu(), edit = NSMenu(title: "Edit")
        app.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        app.addItem(withTitle: "Quit Perch", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        for (name, action, key) in [("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste), "v"), ("Select All", #selector(NSText.selectAll), "a")] { edit.addItem(withTitle: name, action: action, keyEquivalent: key) }
        for menu in [app, edit] { let item = NSMenuItem(); item.submenu = menu; bar.addItem(item) }
        NSApp.mainMenu = bar
    }

    /// ⌃⌥Space, down and up. This way needs no permission.
    private func shortcut() {
        let kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            let down = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            MainActor.assumeIsolated { Island.shared.shortcut(down) }
            return noErr
        }, kinds.count, kinds, nil, nil)
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x5052_4348, id: 1), GetApplicationEventTarget(), 0, &keys)
    }
}
