// SPDX-License-Identifier: GPL-3.0-or-later
//
//  perch "mute and lock my mac"    ask from the command line
//  perch mcp                       the tools Perch's own Claude uses

import Darwin
import Foundation

let door = ProcessInfo.processInfo.environment["PERCH_DOOR"] ?? NSHomeDirectory() + "/Library/Application Support/Perch/door"

/// One message out, one back. Nil when Perch isn't running.
func knock(_ words: [String: Any]) -> [String: Any]? {
    guard let data = try? JSONSerialization.data(withJSONObject: words) else { return nil }
    let line = socket(AF_UNIX, SOCK_STREAM, 0)
    defer { close(line) }
    var on: Int32 = 1, address = sockaddr_un()
    setsockopt(line, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    guard line >= 0, door.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
    address.sun_family = sa_family_t(AF_UNIX)
    withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: Array(door.utf8)) }
    guard withUnsafePointer(to: &address, { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(line, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }) == 0 else { return nil }
    let file = FileHandle(fileDescriptor: line, closeOnDealloc: false)
    guard (try? file.write(contentsOf: data)) != nil else { return nil }
    shutdown(line, SHUT_WR)
    guard let back = try? file.readToEnd() else { return nil }
    return (try? JSONSerialization.jsonObject(with: back)) as? [String: Any]
}

func say(_ words: String, to file: FileHandle = .standardOutput) { try? file.write(contentsOf: Data((words + "\n").utf8)) }

func tool(_ name: String, _ about: String, _ fields: [String: Any], needs: [String] = []) -> [String: Any] {
    ["name": name, "description": about, "inputSchema": ["type": "object", "properties": fields, "required": needs] as [String: Any]]
}
let word: [String: Any] = ["type": "string"], number: [String: Any] = ["type": "number"]
let spots = ["left", "right", "top", "bottom", "full", "center", "topLeft", "topRight", "bottomLeft", "bottomRight", "leftThird", "middleThird", "rightThird"]
let tools: [[String: Any]] = [
    tool("do", "One simple thing, said as a sentence: open or quit an app, open a website, a link or a full file path, volume 40, brighter, mute, pause, next song, dark mode, lock, sleep, take a screenshot, keep awake, timer for 5 minutes, search the web for something.", ["sentence": word], needs: ["sentence"]),
    tool("arrange", "Put windows in place, opening the apps if needed. Leave app out for the window in front.", ["windows": ["type": "array", "items": ["type": "object", "properties": ["app": word, "spot": ["type": "string", "enum": spots], "display": ["type": "string", "enum": ["laptop", "big"]]], "required": ["spot"]] as [String: Any]]], needs: ["windows"]),
    tool("windows", "The screens, the app in front, and every open window.", [:]),
    tool("look", "A picture of one app's window, even behind others. click, type, press and scroll then act in that window, without disturbing the person. Opens the app if needed. title picks a window by words in its title. Without app: the whole main screen, and your clicks move the person's pointer.", ["app": word, "title": word]),
    tool("click", "Click a spot in the last picture from look.", ["x": number, "y": number, "count": number, "right": ["type": "boolean"]], needs: ["x", "y"]),
    tool("type", "Type text where the cursor is.", ["text": word], needs: ["text"]),
    tool("press", "Press a key, like return, tab, escape, down or a letter, holding cmd, shift, option or control.", ["key": word, "with": ["type": "array", "items": word]], needs: ["key"]),
    tool("scroll", "Scroll at a spot in the last picture. down is in pixels; below zero goes up.", ["x": number, "y": number, "down": number], needs: ["x", "y"]),
    tool("point", "Show the person a spot on their screen, with a few words beside it.", ["x": number, "y": number, "label": word], needs: ["x", "y", "label"]),
    tool("tell", "Hand this request to another job from the notes, when it is really a change to that job.", ["job": number, "words": word], needs: ["job", "words"]),
    tool("ask", "Ask the person yes or no, on the Mac and their phone, and wait. Use it before anything that can't be undone.", ["question": word, "detail": word], needs: ["question"]),
    tool("permission", "Used by Claude Code itself to ask for permission.", ["tool_name": word, "input": ["type": "object"], "tool_use_id": word]),
]

/// The Model Context Protocol: one JSON message per line, in and out.
func serve() {
    let out = NSLock(), work = DispatchQueue(label: "perch.tools", attributes: .concurrent)
    @Sendable func send(_ id: Any, _ key: String, _ value: Any) {
        guard let data = try? JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": id, key: value]) else { return }
        out.withLock { try? FileHandle.standardOutput.write(contentsOf: data + Data([10])) }
    }
    while let line = readLine() {
        guard let message = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any], let id = message["id"], let method = message["method"] as? String else { continue }
        let about = message["params"] as? [String: Any] ?? [:]
        switch method {
        case "initialize":
            send(id, "result", ["protocolVersion": about["protocolVersion"] as? String ?? "2025-06-18", "capabilities": ["tools": [String: Any]()], "serverInfo": ["name": "perch", "version": "1.0"]] as [String: Any])
        case "ping": send(id, "result", [String: Any]())
        case "tools/list": send(id, "result", ["tools": tools])
        case "tools/call":
            nonisolated(unsafe) let (id, name, input) = (id, about["name"] as? String ?? "", about["arguments"] as? [String: Any] ?? [:])
            work.async {
                let back = knock(["perch": "tool", "name": name, "input": input, "job": ProcessInfo.processInfo.environment["PERCH_JOB"] ?? ""]) ?? ["text": "Perch isn't running.", "failed": true]
                var content: [[String: Any]] = [["type": "text", "text": back["text"] as? String ?? ""]]
                if let picture = back["picture"] as? String { content.append(["type": "image", "data": picture, "mimeType": "image/jpeg"]) }
                send(id, "result", ["content": content, "isError": back["failed"] as? Bool ?? false] as [String: Any])
            }
        default: send(id, "error", ["code": -32601, "message": "Perch doesn't know \(method)."] as [String: Any])
        }
    }
}

let words = CommandLine.arguments.dropFirst()
if words.first == "mcp" { serve() } else if words.isEmpty || words.first == "--help" || words.first == "-h" {
    say("Say what you need, like: perch \"spotify on the left, chrome on the right\"")
} else {
    guard let back = knock(["perch": "ask", "text": words.joined(separator: " ")]) else { say("Perch isn't running. Open it first.", to: .standardError); exit(1) }
    say(back["text"] as? String ?? "")
    exit(back["failed"] as? Bool == true ? 1 : 0)
}
