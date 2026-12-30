# Something's wrong

| You see | Do this |
|---|---|
| "Perch" Not Opened | Press **Done**, not Move to Bin. Then System Settings, Privacy & Security, scroll down, **Open Anyway** |
| "You can't open the application because it is not responding" | macOS still holds the first, blocked try. Restart the Mac and open Perch again. Or in Terminal: `pkill -9 -x Perch; sleep 1; open /Applications/Perch.app` |
| A round button won't get its tick | Switch Perch off and on again in that list in System Settings, then open Perch again |
| Permissions are gone after you built it yourself | macOS ties them to the signature. Build with `SIGN_AS="your certificate"` |
| **⌃⌥Space** does nothing | Another app has it. Or Accessibility is off for Perch |
| "Get Claude Code" | Whole jobs need it. Install it, run `claude` once in Terminal and sign in |
| "Paste web address" doesn't take it | Copy the address first. It must start with `https` and show Perch when you open it |
| The phone says "Can't reach your Mac" | The Mac is asleep, offline, or Perch isn't open. It comes back by itself |
| "Scan again" | The code was used or is older than ten minutes, or that device was removed. Make a new code |
| No sound in the browser's ear | Allow the microphone. Some browsers can't turn speech into text: type instead |
| The screen's picture is black | Allow Screen Recording for Perch on the Mac |
| It closed too much, or deleted something | Undo, or look in the Trash |

Still stuck? [Tell us](https://github.com/saitec/perch/issues/new/choose) what you saw, what you expected, and your macOS version.
