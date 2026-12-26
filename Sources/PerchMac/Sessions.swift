// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 MF DEV, Adrian and the Openbar contributors
//
//  What Openbar is about: the Claude Code sessions in your terminals, in the
//  notch. The hook, the way it answers a permission and the care around the
//  settings file come from Openbar's ClaudeHookInstaller.swift and
//  ClaudeHookMessage.swift.

import Foundation
import PerchKit

package enum Hooks {
    package static let events = ["SessionStart", "SessionEnd", "UserPromptSubmit", "PostToolUse", "PermissionRequest", "Notification", "Stop"]
    package static let marker = "# perch-hook"
    package static var file: URL { FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude/settings.json") }

    /// The Mac's own `nc` hands the event over and prints the answer. With Perch closed it reaches nobody and Claude Code carries on.
    package static func command(_ socket: String) -> String { "/usr/bin/nc -U '\(socket.replacingOccurrences(of: "'", with: "'\\''"))' 2>/dev/null; exit 0 \(marker)" }

    package static func isOn(_ settings: [String: Any], _ command: String) -> Bool {
        let hooks = settings["hooks"] as? [String: Any] ?? [:]
        return events.allSatisfy { event in (hooks[event] as? [[String: Any]] ?? []).contains { ($0["hooks"] as? [[String: Any]] ?? []).contains { $0["command"] as? String == command } } }
    }
    package static func removed(_ settings: [String: Any]) -> [String: Any] {
        var settings = settings
        guard var hooks = settings["hooks"] as? [String: Any] else { return settings }
        for (event, value) in hooks {
            guard let groups = value as? [[String: Any]] else { continue }
            // Only ever takes out its own lines.
            let kept = groups.compactMap { group -> [String: Any]? in
                guard let entries = group["hooks"] as? [[String: Any]] else { return group }
                let rest = entries.filter { ($0["command"] as? String)?.contains(marker) != true }
                guard rest.count != entries.count else { return group }
                var group = group
                group["hooks"] = rest
                return rest.isEmpty ? nil : group
            }
            hooks[event] = kept.isEmpty ? nil : kept
        }
        settings["hooks"] = hooks.isEmpty ? nil : hooks
        return settings
    }
    package static func added(_ settings: [String: Any], _ command: String) -> [String: Any] {
        var settings = removed(settings), hooks = settings["hooks"] as? [String: Any] ?? [:]
        for event in events {
            var group: [String: Any] = ["hooks": [["type": "command", "command": command, "timeout": event == "PermissionRequest" ? 600 : 5]]]
            if ["PostToolUse", "PermissionRequest"].contains(event) { group["matcher"] = "*" }
            hooks[event] = (hooks[event] as? [[String: Any]] ?? []) + [group]
        }
        settings["hooks"] = hooks
        return settings
    }

    package static func read(_ file: URL = file) throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [:] }
        let data = try Data(contentsOf: file)
        if data.allSatisfy({ [32, 10, 13, 9].contains($0) }) { return [:] }
        guard let settings = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { throw Oops("Claude Code's settings file can't be read, so Perch left it alone.") }
        return settings
    }
    /// Changes the file in one step and keeps a copy of what was there. Claude Code writes to it too, so if it moved meanwhile, start over.
    package static func update(_ file: URL = file, _ change: ([String: Any]) -> [String: Any]) throws {
        let file = file.resolvingSymlinksInPath()
        for _ in 0..<3 {
            let before = try? Data(contentsOf: file), settings = try read(file), next = change(settings)
            if NSDictionary(dictionary: next).isEqual(to: settings) { return }
            let data = try JSONSerialization.data(withJSONObject: next, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let rights = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.posixPermissions] ?? 0o600
            if let before {
                // Settings can hold keys, so the copy is for the owner alone.
                let copy = file.appendingPathExtension("before-perch")
                if !FileManager.default.fileExists(atPath: copy.path), !FileManager.default.createFile(atPath: copy.path, contents: before, attributes: [.posixPermissions: 0o600]) { throw Oops("Perch couldn't keep a copy of the settings, so it changed nothing.") }
            }
            guard (try? Data(contentsOf: file)) == before else { continue }
            let fresh = file.deletingLastPathComponent().appending(path: ".perch-\(UUID().uuidString)")
            guard FileManager.default.createFile(atPath: fresh.path, contents: data + Data([10]), attributes: [.posixPermissions: rights]) else { throw Oops("Perch couldn't write Claude Code's settings.") }
            guard rename(fresh.path, file.path) == 0 else { try? FileManager.default.removeItem(at: fresh); throw Oops("Perch couldn't write Claude Code's settings.") }
            return
        }
        throw Oops("Claude Code was busy with its settings. Try again.")
    }

    /// What Claude Code reads back.
    package static func answer(_ reply: Reply, suggestions: Any?) -> Data {
        var decision: [String: Any] = reply == .no ? ["behavior": "deny", "message": "The user said no, from Perch."] : ["behavior": "allow"]
        // "Always" hands back the rules Claude Code itself offered, unchanged.
        if reply == .always, let suggestions { decision["updatedPermissions"] = suggestions }
        return (try? JSONSerialization.data(withJSONObject: ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision]])) ?? Data()
    }
    /// The whole command, or every argument when it isn't one.
    package static func detail(_ input: [String: Any]) -> String {
        if let command = input["command"] as? String { return command }
        return input.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value as? String ?? (try? JSONSerialization.data(withJSONObject: $0.value, options: [.fragmentsAllowed])).flatMap { String(data: $0, encoding: .utf8) } ?? "")" }.joined(separator: "\n")
    }
    package static func title(_ tool: String) -> String {
        switch tool {
        case "Bash": "Run this command?"
        case "Edit", "MultiEdit", "NotebookEdit": "Change this file?"
        case "Write": "Write this file?"
        case "WebFetch": "Read this page?"
        case "ExitPlanMode": "Go ahead with this plan?"
        default: "Use \(tool.replacingOccurrences(of: "mcp__", with: "").replacingOccurrences(of: "__", with: ": ").replacingOccurrences(of: "_", with: " "))?"
        }
    }
}
