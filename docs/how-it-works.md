# How it works

![What talks to what](diagrams/parts.svg)

## One sentence

`Sentence.swift` reads it first, on your Mac, in no time. It understands the whole sentence or none of it. "Open Safari and mute" is done at once. "Open Safari and write a poem" isn't half done: all of it becomes a job.

## One job

![The life of a job](diagrams/job.svg)

`Claude.swift` starts your own Claude Code, one process for each job, so many run side by side. It gets three things:

- **Rules.** Finish the whole job. Files and commands first, then the web, then clicking. Check the result before saying it's done. Answer in four words.
- **A sandbox.** Commands write only in `~/Perch`. If the sandbox isn't there, no job starts.
- **A few tools**, through a helper that belongs to that one job: do a simple sentence, arrange windows, look at a window, click, type, press, scroll, point, ask, pass words to another job.

Every use of a tool goes through `Brain.use`. That's where a yes is asked for. There is no other way to act.

## Behind your windows

`Reach.swift` sends clicks and keys straight to a window that isn't in front, so your pointer and the window you're working in stay yours.

Before a click, it reads the button's label. Send, Buy, Pay, Delete, Post and the like wait for your yes, and after it the label is read once more. In a terminal, every command waits.

## The light

`Light.swift` draws around the whole screen and lets every click through. Blue works, warm asks. It runs out of the notch when a job starts, and back in when the last one ends.

## The mess

`Traces.swift` looks at your windows before and after each step. What appeared while the job was acting on that app is the job's. What was there before is yours, and never touched. When in doubt, it's yours. Files go to the Trash, and Undo brings them back.

## What you carry

It holds no jobs and no history. It gets a small picture of what's going on, sealed, and sends back sentences, answers and taps. The iPhone app looks for your Mac on the network first, and calls the relay when it can't find it. Browsers can't do the first, so they always use the relay.

The relay is [80 lines](../Web/relay.js) and stores nothing. [How devices get in](protocol.md)

## Proof

| | On | What it does |
|---|---|---|
| `mac` | a real Mac | Sentences, tools, tidying, encryption, a stranger who tries to get in, then the installer and the pictures |
| `phone` | a real Mac | Builds the iPhone app, for the simulator and for a real one |
| `web` | Linux | A real browser, the real relay and a pretend Mac: signing in, talking, breaking in, bad days, every size of screen |
| `together` | a real Mac | Installs Perch from the DMG, pairs the iPhone app and a browser, lets them run the Mac, and looks at what it did |

In these, a stand-in plays Claude Code. It uses the real tools, but it doesn't think.
