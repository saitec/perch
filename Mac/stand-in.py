#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""A pretend Claude Code for the checks. It thinks nothing, but it speaks the
same lines and uses Perch's real tools, so everything around it gets tested."""
import base64, json, os, subprocess, sys, time

args = sys.argv[1:]
after = lambda name: args[args.index(name) + 1] if name in args else None
say = lambda **line: print(json.dumps(line), flush=True)
steps = 0


def step(name, **given):
    global steps
    steps += 1
    say(type="assistant", message={"content": [{"type": "tool_use", "id": f"t{steps}", "name": name, "input": given}]})


def finish(words): say(type="result", result=words, is_error=False)


class Tools:
    """Perch's own tools, over the same door the real one uses."""
    def __init__(self):
        mac = json.loads(after("--mcp-config"))["mcpServers"]["mac"]
        self.server = subprocess.Popen([mac["command"], *mac["args"]], env={**os.environ, **mac["env"]}, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        self.count = 0

    def use(self, name, **given):
        step("mcp__mac__" + name, **given)
        self.count += 1
        self.server.stdin.write(json.dumps({"jsonrpc": "2.0", "id": self.count, "method": "tools/call", "params": {"name": name, "arguments": given}}) + "\n")
        self.server.stdin.flush()
        back = json.loads(self.server.stdout.readline())["result"]
        print(name, given, back["content"][0]["text"], file=open("stand-in.log", "a"))
        return back


def behind(app, words):
    """Writes in the middle of an app's window, wherever that window is."""
    mac = Tools()
    seen = mac.use("look", app=app)
    size = next((w for w in seen["content"][0]["text"].split() if "×" in w), "0×0.").rstrip(".").split("×")
    mac.use("click", x=int(size[0]) / 2, y=int(size[1]) / 2)
    mac.use("type", text=words)
    time.sleep(1)
    seen = mac.use("look", app=app)
    if len(seen["content"]) > 1: open(f"{app}.jpg", "wb").write(base64.b64decode(seen["content"][1]["data"]))
    time.sleep(6)
    open("letter.txt", "w").write(words)
    finish(f"Your letter is ready\n\nI wrote it in {app} and kept a copy in letter.txt.")


say(type="system", subtype="init", session_id="stand-in")
for line in iter(sys.stdin.readline, ""):
    request = json.loads(line)["message"]["content"].split("The request: ")[-1]
    if "cut off" in request: finish("Picked it up again.")
    elif "fall over" in request: step("Bash", description="Falling over"); time.sleep(0.3); os._exit(1)
    elif "wait for me" in request:
        step("Bash", description="Waiting")
        finish("You said: " + json.loads(sys.stdin.readline())["message"]["content"])
    elif "leave a mess" in request:
        open("report.txt", "w").write("Here it is.")
        os.makedirs("scraps/more", exist_ok=True)
        open("scraps/more/one.txt", "w").write("scrap")
        finish("Your report is ready\n\nIt's in report.txt.")
    elif "open the page" in request:
        Tools().use("do", sentence="open " + request.split()[-1])
        time.sleep(4)
        finish("Page is open")
    elif "look around" in request:
        Tools().use("look")
        finish("Had a look")
    elif "send it" in request:
        behind("Google Chrome", "")
    elif "write in" in request: behind(request.split("write in ")[1].split(":")[0], request.split(": ")[1])
    else: finish("Did it: " + request)
