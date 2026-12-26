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
    case general = "General", phones = "Phones", agents = "Agents"
    public var id: String { rawValue }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .phones: "iphone"
        case .agents: "terminal"
        }
    }
}

public struct SettingsView: View {
    @State var page: Page
    public init(_ page: Page = .general) { _page = State(initialValue: page) }
    public var body: some View {
        TabView(selection: $page) {
            ForEach(Page.allCases) { page in
                Tab(page.rawValue, systemImage: page.symbol, value: page) {
                    switch page {
                    case .general: GeneralPage()
                    case .phones: PhonesPage()
                    case .agents: AgentsPage()
                    }
                }
            }
        }
        .frame(width: 520, height: 600)
        .onReceive(NotificationCenter.default.publisher(for: AppDelegate.turned)) { if let page = $0.object as? Page { self.page = page } }
    }
}

// MARK: - General

struct GeneralPage: View {
    @AppStorage("model") private var model = "sonnet"
    @State private var passes = Passes()
    @State private var startsUp = SMAppService.mainApp.status == .enabled
    @State private var trouble: String?

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 92, height: 92).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Perch").font(.script(34))
                        Text("Hold ⌃⌥Space and say it. Tap to type.").foregroundStyle(.secondary)
                    }
                }
            }
            Section("Let him") {
                pass("Hear you", "mic", passes.ear) { Task { _ = await Ear.ask(); passes = Passes(); if !passes.ear { Passes.open("Privacy_Microphone") } } }
                pass("Move and click", "cursorarrow.click", passes.hands) { Hands.ask() }
                pass("See the screen", "eye", passes.eyes) { Eyes.ask() }
            }
            Section {
                LabeledContent("Claude Code") { if Claude.program != nil { Text("Found") } else { Link("Get it", destination: URL(string: "https://claude.com/claude-code")!) } }
                Picker("Model", selection: $model) { ForEach(Claude.models, id: \.0) { Text($0.1).tag($0.0) } }
                    .onChange(of: model) { Brain.shared.claude.stop() }
            } header: { Text("Bigger requests") }
            Section {
                Toggle("Open at login", isOn: $startsUp).onChange(of: startsUp) {
                    do { if startsUp { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { trouble = error.localizedDescription; startsUp = SMAppService.mainApp.status == .enabled }
                }
                if let trouble { Text(trouble).foregroundStyle(.red) }
                Button("Quit Perch") { NSApp.terminate(nil) }
            }
        }
        .formStyle(.grouped)
        // macOS doesn't tell when a switch is flipped, so look while the page is open.
        .task { while !Task.isCancelled { passes = Passes(); try? await Task.sleep(for: .seconds(1)) } }
    }
    private func pass(_ name: String, _ symbol: String, _ on: Bool, _ ask: @escaping () -> Void) -> some View {
        LabeledContent { if on { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("Allowed") } else { Button("Allow", action: ask) } } label: { Label(name, systemImage: symbol) }
    }
}
@MainActor
private struct Passes {
    var ear = Ear.isAllowed, hands = Hands.isAllowed, eyes = Eyes.isAllowed
    static func open(_ page: String) { if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)") { NSWorkspace.shared.open(url) } }
}

// MARK: - Phones

struct PhonesPage: View {
    @State private var phones = Phones.shared
    var body: some View {
        Form {
            Section {
                if let invite = phones.invite {
                    VStack(spacing: 14) {
                        if let code = Self.code(invite.link.absoluteString) { Image(nsImage: code).interpolation(.none).resizable().frame(width: 230, height: 230).padding(14).background(.white, in: .rect(cornerRadius: 20)).accessibilityLabel("Code to scan with your iPhone") }
                        Text("Scan with Perch on your iPhone").font(.headline)
                        Text("Works once. That phone can then control this Mac.").foregroundStyle(.secondary)
                        HStack {
                            Button("Copy link") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(invite.link.absoluteString, forType: .string) }
                            Button("Cancel") { phones.withdraw() }
                        }
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                } else {
                    HStack {
                        Text("Your Mac, from your phone").font(.title3.bold())
                        Spacer()
                        Button("Add a phone") { phones.offer() }.buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 4)
                }
                if let trouble = phones.trouble { Text(trouble).foregroundStyle(.red) }
            }
            if !phones.all.isEmpty {
                Section("Your phones") {
                    ForEach(phones.all) { phone in
                        LabeledContent { Button("Remove", role: .destructive) { phones.remove(phone.id) } } label: {
                            Label { Text(phone.name); Text(phones.online.contains(phone.id) ? "Here now" : "Last here \(phone.seen.formatted(.relative(presentation: .named)))") } icon: { Image(systemName: "iphone") }
                        }
                    }
                }
            }
            Section { LabeledContent("Away from home") { Link("Tailscale on both", destination: URL(string: "https://tailscale.com/download")!) } }
        }
        .formStyle(.grouped)
    }
    static func code(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        (filter.message, filter.correctionLevel) = (Data(text.utf8), "L")
        guard let small = filter.outputImage else { return nil }
        let big = NSCIImageRep(ciImage: small.transformed(by: .init(scaleX: 8, y: 8))), image = NSImage(size: big.size)
        image.addRepresentation(big)
        return image
    }
}

// MARK: - Agents

struct AgentsPage: View {
    @State private var isOn = false
    @State private var trouble: String?
    @State private var brain = Brain.shared
    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding { isOn } set: { set($0) }) {
                    Text("Show Claude Code sessions")
                    Text("Say yes or no from the notch or your phone.")
                }
                if let trouble { Text(trouble).foregroundStyle(.red) }
            } footer: { Text("Adds one hook to ~/.claude/settings.json and keeps a backup. Restart open sessions.") }
            if !brain.sessions.isEmpty { Section("Now") { ForEach(brain.sessions) { SessionRow($0) } } }
        }
        .formStyle(.grouped).onAppear(perform: look)
    }
    private func look() { isOn = (try? Hooks.isOn(Hooks.read(), Hooks.command(AppDelegate.door))) ?? false }
    private func set(_ on: Bool) {
        do { try Hooks.update { on ? Hooks.added($0, Hooks.command(AppDelegate.door)) : Hooks.removed($0) }; trouble = nil } catch { trouble = error.localizedDescription }
        look()
    }
}
