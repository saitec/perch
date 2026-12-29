// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings, in the Mac's own form. The first page doubles as the hello.

import AVFoundation
import CoreImage.CIFilterBuiltins
import PerchKit
import PerchUI
import ServiceManagement
import Speech
import SwiftUI

public enum Page: String, CaseIterable, Identifiable {
    case hello = "Perch", phones = "Phones", more = "More"
    public var id: String { rawValue }
    var symbol: String {
        switch self {
        case .hello: "sparkle"
        case .phones: "iphone"
        case .more: "slider.horizontal.3"
        }
    }
}

public struct SettingsView: View {
    @State var page: Page
    public init(_ page: Page = .hello) { _page = State(initialValue: page) }
    public var body: some View {
        TabView(selection: $page) {
            ForEach(Page.allCases) { page in
                Tab(page.rawValue, systemImage: page.symbol, value: page) {
                    switch page {
                    case .hello: HelloPage()
                    case .phones: PhonesPage()
                    case .more: MorePage()
                    }
                }
            }
        }
        .frame(width: 460, height: 480)
        .onReceive(NotificationCenter.default.publisher(for: AppDelegate.turned)) { if let page = $0.object as? Page { self.page = page } }
    }
}

// MARK: - Hello

/// Three things to allow, and how to start.
public struct HelloPage: View {
    @State private var passes = Passes()
    /// macOS asks about the screen only once. After that the switch itself is the way.
    @State private var lookAsked = 0
    public init() {}
    public var body: some View {
        VStack(spacing: 0) {
            Bloom(.resting).frame(width: 176, height: 176)
            Text("Perch").font(.fig(44)).tracking(-1.2)
            HStack(spacing: 22) {
                pass("Let Perch hear you", "mic.fill", passes.ear) { Task { _ = await Ear.ask(); passes = Passes(); if !passes.ear { Passes.open("Privacy_Microphone") } } }
                pass("Let Perch move and click", "cursorarrow.click", passes.hands) { Hands.ask() }
                pass("Let Perch see the screen", "eye.fill", passes.eyes) { lookAsked += 1; if lookAsked > 1 { Passes.open("Privacy_ScreenCapture") } else { Eyes.ask() } }
                if Claude.program == nil { pass("Get Claude Code", "arrow.down", false) { NSWorkspace.shared.open(URL(string: "https://claude.com/claude-code")!) } }
            }
            .padding(.top, 20)
            // How to start, drawn instead of explained.
            HStack(spacing: 8) { ForEach(["⌃", "⌥", "space"], id: \.self) { key in Text(key).font(.fig(15)).padding(.horizontal, key == "space" ? 34 : 13).frame(height: 38).background(Ink.wash, in: .rect(cornerRadius: 9, style: .continuous)) } }
                .padding(.top, 30).accessibilityElement().accessibilityLabel("Hold Control, Option and Space, and say it")
        }
        .foregroundStyle(Ink.words).frame(maxWidth: .infinity, maxHeight: .infinity).background { Sky(at: 2.4) }.environment(\.isOnSky, true).environment(\.colorScheme, .dark)
        // macOS doesn't tell when a switch is flipped, so look while the page is open.
        .task { while !Task.isCancelled { passes = Passes(); passes.keep(); try? await Task.sleep(for: .seconds(1)) } }
        // Closed by hand is a decision too. A restart by macOS in the middle isn't.
        .onDisappear { UserDefaults.standard.set(true, forKey: "met") }
    }
    private func pass(_ name: String, _ symbol: String, _ on: Bool, _ ask: @escaping () -> Void) -> some View {
        Button(action: ask) { Label(name, systemImage: symbol) }.buttonStyle(Dot(62, on: !on)).disabled(on)
            .overlay(alignment: .topTrailing) { if on { Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(Ink.deep, Ink.good) } }
            .help(name).accessibilityValue(on ? "Allowed" : "")
    }
}
@MainActor
package struct Passes {
    var ear = Ear.isAllowed, hands = Hands.isAllowed, eyes = Eyes.isAllowed
    /// Remembers what was allowed once, and that setting up is over when all of it is.
    @MainActor func keep() {
        if hands { UserDefaults.standard.set(true, forKey: "had hands") }
        if eyes { UserDefaults.standard.set(true, forKey: "had eyes") }
        if ear, hands, eyes { UserDefaults.standard.set(true, forKey: "met") }
    }
    /// The first page comes back until it's done, and when something that worked is gone. Never for what somebody chose to leave off.
    package static func isMissing(met: Bool, had: [Bool], has: [Bool]) -> Bool { !met || zip(had, has).contains { $0 && !$1 } }
    @MainActor static var isNeeded: Bool {
        let now = Passes(), old = UserDefaults.standard
        return isMissing(met: old.bool(forKey: "met"), had: [old.bool(forKey: "had hands"), old.bool(forKey: "had eyes")], has: [now.hands, now.eyes])
    }
    static func open(_ page: String) { if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)") { NSWorkspace.shared.open(url) } }
}

// MARK: - Phones

public struct PhonesPage: View {
    @State private var phones: Phones
    @State private var isAsking = false
    @State private var wasWrong = false
    /// What's typed so far of the code on a Charm. Nil when nobody is adding one.
    @State private var charm: String?
    @FocusState private var isTyping: Bool
    public init(_ phones: Phones? = nil, charm: String? = nil) { (_phones, _charm) = (State(initialValue: phones ?? .shared), State(initialValue: charm)) }
    public var body: some View {
        VStack(spacing: 18) {
            if phones.isForCharm {
                Text("Looking for it")
                icon("Cancel", "xmark") { phones.withdraw() }
            } else if let typed = charm {
                TextField("", text: Binding { typed } set: { type($0) }, prompt: Text("Its code").foregroundStyle(Ink.faint))
                    .textFieldStyle(.plain).multilineTextAlignment(.center).font(.system(size: 34, weight: .bold, design: .monospaced)).autocorrectionDisabled().focused($isTyping).onAppear { isTyping = typed.isEmpty }
                    .frame(width: 360).padding(.vertical, 14).background(.white.opacity(0.14), in: .rect(cornerRadius: 24, style: .continuous)).accessibilityLabel("The code your Charm shows")
                HStack(spacing: 12) {
                    icon("Show the page to give your Muse", "doc") { if let page = phones.page() { NSWorkspace.shared.activateFileViewerSelecting([page]) } else { visit(Self.guide) } }
                    icon("Copy what to tell Muse", "text.bubble") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(Self.request, forType: .string) }
                    icon("How it works", "questionmark") { visit(Self.guide) }
                    icon("Cancel", "xmark") { charm = nil }
                }
            } else if let invite = phones.invite {
                if let code = Self.code(invite.link.absoluteString) { Image(nsImage: code).interpolation(.none).resizable().frame(width: 240, height: 240).padding(16).background(.white, in: .rect(cornerRadius: 24, style: .continuous)).accessibilityLabel("Code to scan with your phone") }
                HStack(spacing: 12) {
                    icon("Copy link", "link") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(invite.link.absoluteString, forType: .string) }
                    icon("Cancel", "xmark") { phones.withdraw() }
                }
            } else {
                Image(systemName: "iphone.radiowaves.left.and.right").font(.system(size: 64, weight: .light)).foregroundStyle(Ink.soft).padding(.bottom, 6)
                Button("Add a phone") { phones.offer() }.buttonStyle(Pill(main: true, tall: 40)).accessibilityLabel("Add a phone")
                Button("Add a Charm") { if phones.site == nil { visit(Self.guide) } else { charm = "" } }.buttonStyle(Pill(tall: 34)).accessibilityLabel("Add a Muse Charm")
                ForEach(phones.all) { phone in
                    HStack(spacing: 10) {
                        Circle().fill(phones.online.contains(phone.id) ? Ink.good : Ink.faint).frame(width: 8, height: 8)
                        Text(phone.name.words())
                        icon("Remove", "trash") { phones.remove(phone.id) }
                    }
                }
            }
            if let trouble = phones.trouble { Text(trouble).foregroundStyle(Ink.bad) }
        }
        .font(.fig(15)).foregroundStyle(Ink.words).frame(maxWidth: .infinity, maxHeight: .infinity).background { Sky(at: 2.4) }.overlay(alignment: .bottom) { if phones.invite == nil { web.padding(.bottom, 26) } }.environment(\.isOnSky, true).environment(\.colorScheme, .dark)
    }
    private static let guide = "https://github.com/saitec/perch/blob/main/docs/muse-charm.md"
    private static let request = "Make this file a Space for my Charm, following https://github.com/saitec/perch/blob/main/Charm/AGENTS.md. Don't change the page. Then show me its card."
    /// Four, four and four. The last one sends it off.
    private func type(_ words: String) {
        let signs = String(words.uppercased().filter(Invite.signs.contains).prefix(12))
        charm = stride(from: 0, to: signs.count, by: 4).map { String(signs.dropFirst($0).prefix(4)) }.joined(separator: " ")
        if let code = Invite.code(signs) { charm = nil; phones.offer(charm: code) }
    }
    private func visit(_ page: String) { NSWorkspace.shared.open(URL(string: page)!) }
    /// The way in from anywhere: your own web app.
    private var web: some View {
        HStack(spacing: 10) {
            if let site = phones.site, !wasWrong { Image(systemName: "globe"); Text(URL(string: site)?.host() ?? site).lineLimit(1).truncationMode(.middle) }
            Button(wasWrong ? "Not a web app" : phones.site == nil ? "Paste web address" : "Change", action: connect).buttonStyle(Pill(tall: 32)).disabled(isAsking)
            if phones.site == nil { icon("Get your web app", "questionmark") { NSWorkspace.shared.open(URL(string: "https://github.com/saitec/perch/blob/main/docs/web-app.md")!) } }
        }
        .font(.fig(14)).foregroundStyle(Ink.words).padding(.horizontal, 30)
    }
    private func connect() {
        isAsking = true
        Task {
            if await phones.move(to: NSPasteboard.general.string(forType: .string) ?? "") { UserDefaults.standard.set(phones.site, forKey: "web") } else { wasWrong = true; try? await Task.sleep(for: .seconds(2.5)); wasWrong = false }
            isAsking = false
        }
    }
    private func icon(_ name: String, _ symbol: String, _ action: @escaping () -> Void) -> some View { Button(action: action) { Label(name, systemImage: symbol) }.buttonStyle(Dot(34)).help(name).accessibilityLabel(name) }
    static func code(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        (filter.message, filter.correctionLevel) = (Data(text.utf8), "L")
        guard let small = filter.outputImage else { return nil }
        let big = NSCIImageRep(ciImage: small.transformed(by: .init(scaleX: 8, y: 8))), image = NSImage(size: big.size)
        image.addRepresentation(big)
        return image
    }
}

// MARK: - More

struct MorePage: View {
    @AppStorage("model") private var model = "sonnet"
    @State private var startsUp = SMAppService.mainApp.status == .enabled
    @State private var hears = false
    @State private var trouble: String?
    var body: some View {
        Form {
            Picker("Brain", selection: $model) { ForEach(Claude.models, id: \.0) { Text($0.1).tag($0.0) } }
            Toggle("Open at login", isOn: $startsUp).onChange(of: startsUp) {
                do { if startsUp { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { trouble = error.localizedDescription; startsUp = SMAppService.mainApp.status == .enabled }
            }
            Toggle("Terminal questions too", isOn: Binding { hears } set: { set($0) })
                .help("Claude Code sessions in your terminals ask for a yes in the notch. Adds one hook to ~/.claude/settings.json and keeps a backup. Restart open sessions.")
            if let trouble { Text(trouble).foregroundStyle(.red) }
            Button("Quit") { NSApp.terminate(nil) }
        }
        .formStyle(.grouped).onAppear(perform: look)
    }
    private func look() { hears = (try? Hooks.isOn(Hooks.read(), Hooks.command(AppDelegate.door))) ?? false }
    private func set(_ on: Bool) {
        do { try Hooks.update { on ? Hooks.added($0, Hooks.command(AppDelegate.door)) : Hooks.removed($0) }; trouble = nil } catch { trouble = error.localizedDescription }
        look()
    }
}
