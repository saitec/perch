# Your Mac on your glasses

Say it, and keep walking. Your Mac does it at home.

<img src="pictures/glasses.png" alt="Perch on a lens: a code, ready, what you said, working, a question, done">

**[Try the lens now](https://saitec.github.io/perch/try/glasses/)**, in any browser, with a pretend Mac. Arrow keys and Return are the wristband.

> **Nobody has worn this yet.** The lens page is tested in a window as big as the lens, with arrow keys and a press. The way through your ears is built and its decisions are tested, but no real glasses have been on it. If you have some, [tell us](https://github.com/saitec/perch/issues) what they do.

## Which ones do you have?

| | How you see it | What you need |
|---|---|---|
| **A screen in the lens**: Meta Ray-Ban Display | [On the lens](#on-the-lens) | Nothing on your phone |
| **No screen**: Ray-Ban Meta, Oakley Meta, or anything with a microphone and a speaker | [In your ear](#in-your-ear) | The Perch app on an iPhone |

## On the lens

1. In the Meta AI app, turn on Developer Mode. Meta may want to verify who you are first, and it isn't open in every country.
2. On the Mac: Settings, Devices, **Glasses**. A square code appears.
3. Look at it with your glasses on, and say yes to adding Perch. They'll call it unverified: it never went through Meta's review.
4. Open Perch on the glasses. It shows twelve signs. Type them on the Mac.

<img src="pictures/settings-glasses.png" width="360" alt="The square to look at, and the field for the twelve signs">

The square isn't picked up? In the Meta AI app: App settings, Apps, Web Apps, Connect Web App, and enter the address yourself: your web app's, then `/glasses/`, and what follows it in the square.

| | |
|---|---|
| **Press the field** | The glasses' own dictation opens. Your words appear, and wait |
| **Press Send** | They go to your Mac |
| **Press the cross** | Drops your words, stops a job, says no, puts a result away |
| **Go back** | Closes what you were reading |

A question takes two presses. The first shows the whole command. At its end the yes appears, one step away from where your finger is, so pressing twice by accident is a no.

Where Meta AI may use web apps, you can also say "Ask my Mac to run the tests". Meta AI puts the words on the lens. It can't send them, and it can't answer a question.

A lens adds light to the street behind it. So there's no sky here, only a glow, and most of the view stays clear.

## In your ear

To an iPhone, glasses are a headset, and the taps on their frame are the taps for music. Perch listens for those.

1. Connect the [iPhone app](start.md#the-iphone-app) to your Mac.
2. In the app: the Mac symbol, the glasses symbol, **Start**.
3. Put the phone in your pocket. It can be locked.

<img src="pictures/phone-glasses.png" width="240" alt="Ready, with the glasses' name and a green dot">

| Tap the frame | |
|---|---|
| **Twice** | Talk. Stop talking, and it goes to your Mac. You hear it back, so you know what was understood |
| **Once** | Done talking, or be quiet |
| **Three times** | Say that again |

Say **stop** and the job stops. When it's done, you hear the result.

A question is read to you, all of it. Then tap twice and say only **yes** or **no**. Before the end there is no yes, and a sentence with a yes in it isn't one. A long command, or one full of signs, can't be followed by ear: for those you hear that your phone has it, and only a no works from the glasses.

**So it's always there.** In the Shortcuts app, make an automation: when your glasses connect over Bluetooth, run **Use my glasses**. Then Perch starts with them, even if you had closed it.

While it's on, two taps mean Perch and not the next song. Press **Stop**, or start your music again, and they're yours.

## What it can't do

- **See.** It can't use the camera. Meta's own kit could, but it isn't open source, it reports back to Meta, and an app with it needs Meta's blessing. Perch has none of it inside.
- **Hear you on the lens by itself.** The page uses the glasses' dictation instead of the microphone.
- **Tap you on the shoulder.** While the page on the lens is closed, it can't tell you a job is done. In your ear, it can.

## Who can see what

What travels between your Mac and either way in is sealed, and the meeting place can't read it.

- **On the lens**, the square holds an address and where your Mac waits, never a key. The key comes from the twelve signs, which work once and change every ten minutes. Words you dictate go through the glasses' own dictation, which is Meta's.
- **In your ear**, your voice becomes words on the iPhone and never leaves it. Answers are only said when something is on your ears, never out loud from the phone.

Lost them? Settings, Devices, the bin beside them. That ends it at once.

[How twelve signs become a key](protocol.md#twelve-signs)

## Where this comes from

Tapping the frame like a music player, starting when Bluetooth connects, and keeping it to one title and one button: that's what [Lucas Hilu](https://x.com/lucashilu76/status/2137020383408574701) found out while building Meta Dot. His app talks to ChatGPT and isn't open source, so none of it is in here. The lens follows [Meta's guides for web apps](https://wearables.developer.meta.com/docs/develop/webapps/).
