#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
#  Installs Perch from the DMG, pairs the iPhone app in a simulator with it,
#  then lets the phone run the Mac and looks at what the Mac did.
set -euo pipefail
cd "$(dirname "$0")/.."
# It gives itself permissions and moves windows about, so only on a throwaway Mac.
[[ "${GITHUB_ACTIONS:-}" == true ]] || { echo "Only for GitHub's Macs."; exit 1; }
mkdir -p together
# macOS has no `timeout`.
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }
failed=0
prove() { local what=$1; shift; for _ in $(seq 1 "${tries:-20}"); do if "$@" >/tmp/why.txt 2>&1; then echo "✓ $what"; return; fi; sleep 1; done; echo "✗ $what"; grep -E "✗|error|failed" /tmp/why.txt | tail -8 || true; failed=1; }

xcodebuild -project Phone/Perch.xcodeproj -scheme Perch -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath build/sim CODE_SIGN_IDENTITY=- -quiet build
id=$(xcrun simctl list devices available -j | jq -r '[.devices | to_entries[] | select(.key | contains("iOS-26") or contains("iOS-27")) | .value[] | select(.name | test("^iPhone [0-9]+ Pro$"))] | last | .udid')
xcrun simctl boot "$id"; xcrun simctl bootstatus "$id" -b >/dev/null
xcrun simctl install "$id" build/sim/Build/Products/Debug-iphonesimulator/Perch.app
phone() { xcrun simctl launch --terminate-running-process "$id" studio.perch.phone "$@" >/dev/null; }

hdiutil attach build/Perch.dmg -nobrowse -quiet
ditto /Volumes/Perch/Perch.app /Applications/Perch.app
# What a person does by pressing Allow.
for service in kTCCServiceAccessibility kTCCServicePostEvent kTCCServiceScreenCapture; do
  sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service, client, client_type, auth_value, auth_reason, auth_version, indirect_object_identifier) VALUES ('$service', 'studio.perch.mac', 0, 2, 3, 1, 'UNUSED');"
done
for app in com.apple.Safari com.google.Chrome; do
  sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service, client, client_type, auth_value, auth_reason, auth_version, indirect_object_identifier_type, indirect_object_identifier) VALUES ('kTCCServiceAppleEvents', 'studio.perch.mac', 0, 2, 3, 1, 0, '$app');"
done
# The engine gets a stand-in for Claude Code, which uses the real tools.
mkdir -p ~/.local/bin; cp Mac/stand-in.py ~/.local/bin/claude
# The meeting place runs here too, instead of at Cloudflare.
site=http://127.0.0.1:8791
(cd Web && WRANGLER_SEND_METRICS=false npx wrangler dev --port 8791 --ip 127.0.0.1 --show-interactive-dev-session=false > ../together/relay.txt 2>&1 &)
for _ in $(seq 1 60); do curl -sf "$site" >/dev/null && break; sleep 1; done
defaults write studio.perch.mac web "$site"
tries=2 prove "phone, glasses and Charm get through from far away" env PERCH_RELAY="$site" ./build.sh check
open /Applications/Perch.app
sleep 6
perch=/Applications/Perch.app/Contents/Helpers/perch
sum() { [[ "$(limit 20 "$perch" "7 x 6")" == *42* ]]; }
prove "Perch runs and does sums" sum
screencapture -x together/mac-start.png

# From here a stumble is noted, and the rest still runs.
set +e
events() { limit 20 osascript -e "tell application \"System Events\" to $1"; }
front() { events 'get name of first process whose frontmost is true'; }
written() { events 'tell process "TextEdit" to get value of text area 1 of scroll area 1 of window 1'; }
place() { events "tell process \"$1\" to set position of window 1 to {$2, $3}"; events "tell process \"$1\" to set size of window 1 to {$4, $5}"; }
paper() { echo "$1" > "/tmp/$1.txt"; open -a TextEdit "/tmp/$1.txt"; sleep 4; }

# macOS asks once more, by itself, the first time Perch looks. A person presses Allow.
limit 40 "$perch" "please look around" & sleep 6; screencapture -x together/mac-ask.png; events 'click at {512, 387}'; wait
events 'tell process "Perch" to click button 1 of window "Perch"'

# The engine: a job works in a window that is behind another.
letter() { [[ "$(written)" == *"Dear Ada"* ]]; }
paper letter; place TextEdit 200 120 600 480
open "$HOME"; sleep 2; place Finder 100 80 840 620; events 'set frontmost of process "Finder" to true'
sleep 2
was=$(front)
limit 60 "$perch" "please write in TextEdit: Dear Ada, the notch did this." > together/said.txt 2>&1 &
sleep 0.7; screencapture -x together/mac-dispatch.png; sleep 0.8; screencapture -x together/mac-glow.png
prove "a job writes in a window behind others" letter
screencapture -x together/mac-working.png
echo "in front before: $was, now: $(front)"
still() { [[ "$(front)" == "$was" ]]; }
prove "and what was in front stays there" still
prove "it leaves the file it made" grep -q "Dear Ada" "$HOME/Perch/letter.txt"
wait; sleep 2.5; cat together/said.txt; screencapture -x together/mac-done.png

# The same in a web page, where keys and clicks have to look real.
echo '<title>empty</title><textarea style="position:fixed;inset:0;width:100%;height:100%;font-size:40px" oninput="document.title=this.value"></textarea>' > /tmp/page.html
page() { limit 20 osascript -e "tell application \"System Events\" to tell process \"$1\" to get name of every window" | grep -q "Hello page"; }
sudo xattr -dr com.apple.quarantine "/Applications/Google Chrome.app"
for browser in "Safari" "Google Chrome"; do
  [[ "$browser" == Safari ]] && limit 20 open -a Safari /tmp/page.html || limit 20 open -na "Google Chrome" --args --no-first-run --no-default-browser-check /tmp/page.html
  sleep 20; events 'set frontmost of process "Finder" to true'; sleep 1
  limit 60 "$perch" "please write in $browser: Hello page" || true
  prove "a job writes in $browser behind others" page "$browser"
  still || echo "  but $(front) came forward"
  screencapture -x "together/$browser.png"; events "tell process \"$browser\" to get name of every window"
  cp ~/Perch/*.jpg ~/Perch/stand-in.log together/ 2>/dev/null
done
# A button that sends still asks, in a page too.
echo '<title>mail</title><button style="position:fixed;inset:0;width:100%;height:100%;font-size:80px" onclick="document.title=1">Send</button>' > /tmp/mail.html
limit 20 open -a "Google Chrome" /tmp/mail.html; sleep 6; events 'set frontmost of process "Finder" to true'
limit 90 "$perch" "please send it" & sleep 14; screencapture -x together/mac-send.png
unsent() { limit 20 osascript -e 'tell application "System Events" to tell process "Google Chrome" to get name of every window' | grep -q "mail"; }
prove "a Send button waits for a yes" unsent
events 'click at {393, 118}'; wait
# The real one, not signed in here: its sandbox has to start, and it has to ask for the sign-in.
limit 180 npm install -g --silent @anthropic-ai/claude-code
real() { echo '{"type":"user","message":{"role":"user","content":"hello"}}' | limit 90 "$(npm prefix -g)/bin/claude" -p --input-format stream-json --output-format stream-json --verbose --setting-sources "" --settings '{"sandbox":{"enabled":true,"failIfUnavailable":true,"autoAllowBashIfSandboxed":true,"allowUnsandboxedCommands":true}}' --permission-mode acceptEdits --tools Bash > together/real.txt 2>&1 || true; grep -q '/login' together/real.txt; }
prove "Claude Code accepts the sandbox and asks to sign in" real
cp ~/Perch/*.jpg ~/Perch/stand-in.log together/ 2>/dev/null || true

press() {
  limit 90 osascript - "$1" <<'APPLE'
on run argv
  set wanted to item 1 of argv
  set seen to ""
  tell application "System Events" to tell process "Perch"
    set pane to first window whose subrole is "AXStandardWindow"
    set things to entire contents of pane
    repeat with i from 1 to count of things
      set thing to item i of things
      set {what, called, told} to {"", "", ""}
      try
        set what to role of thing
      end try
      try
        set called to name of thing as text
      end try
      try
        set told to description of thing as text
      end try
      if (called is wanted or told is wanted) and what is in {"AXButton", "AXRadioButton"} then
        click thing
        return "pressed " & wanted
      end if
      set seen to seen & what & " " & called & " / " & told & linefeed
    end repeat
    error "no " & wanted & " among " & (count of things) & ":" & linefeed & seen
  end tell
end run
APPLE
}
# Round buttons have no words to look for, so these go by place in the window.
inside() { limit 30 osascript -e "tell application \"System Events\" to tell process \"Perch\"
  set {x, y} to position of (first window whose subrole is \"AXStandardWindow\")
  click at {x + $1, y + $2}
end tell"; }
open /Applications/Perch.app; sleep 2; screencapture -x together/mac-settings.png
press Devices || true; sleep 1; inside 138 258; sleep 2; screencapture -x together/mac-code.png; inside 207 430; sleep 1
code=$(pbpaste); printf '' | pbcopy
[[ "$code" == "$site/#"* ]] || { echo "✗ a code to scan"; screencapture -x together/mac.png; exit 1; }

phone -pair "$code"
phones="$HOME/Library/Application Support/Perch/phones.json"
prove "the phone is let in" grep -q iPhone "$phones"
sleep 3; screencapture -x together/mac-paired.png; xcrun simctl io "$id" screenshot together/phone-paired.png

# Every launch from here comes back with the key from the phone's own keychain.
phone -say "open textedit"
prove "the phone opens an app" pgrep -x TextEdit
paper phone
window() { osascript -e 'tell application "System Events" to tell process "TextEdit" to get {position, size} of window 1'; }
echo "window before: $(window)"
phone -say "textedit on the right"
right() { [[ "$(window | cut -d, -f1)" -ge 400 && "$(window | cut -d, -f3 | tr -d ' ')" -le 1100 ]]; }
prove "the phone moves a window" right
echo "window after: $(window)"
events 'set frontmost of process "TextEdit" to true'; sleep 1
phone -type "Hello from the phone"
typed() { [[ "$(written)" == *"Hello from the phone"* ]]; }
prove "the phone types" typed
phone -say "dark mode"
dark() { [[ "$(defaults read -g AppleInterfaceStyle)" == Dark ]]; }
prove "the phone turns the Mac dark" dark

phone -say "please write in TextEdit: And this came from the phone."
prove "the phone starts a job" grep -q "from the phone" "$HOME/Perch/letter.txt"
sleep 1; screencapture -x together/mac-from-phone.png; xcrun simctl io "$id" screenshot together/phone-job.png
phone -page screen; sleep 8
xcrun simctl io "$id" screenshot together/phone-screen.png; screencapture -x together/mac.png
phone -page ask; sleep 5; xcrun simctl io "$id" screenshot together/phone-ask.png

# And the browser.
open /Applications/Perch.app; sleep 2; press Devices || true; sleep 1; screencapture -x together/mac-phones.png
# The phone in the list pushed the tiles up by half its row.
inside 138 228; sleep 2; screencapture -x together/mac-code-again.png; inside 207 430; sleep 1
code=$(pbpaste)
if [[ "$code" == "$site/#"* ]]; then limit 240 node Web/together.js "$code" together || failed=1; else echo "✗ a link for the browser"; failed=1; fi
screencapture -x together/mac-after-web.png
exit $failed
