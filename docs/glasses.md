# Your Mac on your glasses

Say it, and keep walking. Your Mac does it at home.

Most glasses have no screen. They have a microphone and speakers, and that's enough: you talk, and your Mac answers in your ear.

> **Nobody has worn this yet.** The way through your ears is built and its decisions are tested, but no real glasses have been on it, and [the call](#in-your-ear) it may need while your phone is locked can only be tried on a real iPhone. The lens page is tested in a window as big as the lens, with arrow keys and a press. If you have some, [tell us](https://github.com/saitec/perch/issues) what they do.

## Which ones do you have?

| | Screen | Use | To talk |
|---|---|---|---|
| **Ray-Ban Meta**, **Oakley Meta** | No | [In your ear](#in-your-ear), press **Meta** | Tap twice |
| **Google and Samsung**, by Warby Parker or Gentle Monster | No | [In your ear](#in-your-ear), press **Google** | Swipe forward |
| **Meta Ray-Ban Display** | Yes | [On the lens](#on-the-lens), or in your ear | The wristband |
| **Others, and headphones** that skip a song with two taps | No | [In your ear](#in-your-ear), press **Meta** | Tap twice |

In your ear needs an iPhone with the Perch app. There's no app for Android yet, also not for Google's glasses. The first Google Glass was never made for an iPhone, so it isn't in this list.

## In your ear

To an iPhone, glasses are a headset, and touching their frame is how you control music. Perch listens for that.

1. Connect the [iPhone app](start.md#the-iphone-app) to your Mac.
2. In the app: the Mac symbol, the glasses symbol, then **Meta** or **Google**.
3. Put the phone in your pocket. It can be locked.

<img src="pictures/phone-glasses.png" width="240" alt="Ready, with the glasses' name and a green dot">

| Meta | Google | |
|---|---|---|
| **Tap twice** | **Swipe forward** | Talk. Stop talking, and it goes to your Mac. You hear it back, so you know what was understood |
| **Tap once** | **Tap once** | Done talking, or be quiet |
| **Tap three times** | **Swipe back** | Say that again |

These are what they do for music: next song, pause, song before. For Google's we know them from [a review](https://9to5google.com/2026/12/10/android-xr-audio-glasses-review/), and Google doesn't say whether every iPhone app gets them.

Say **stop** and the job stops. When it's done, you hear the result.

A question is read to you, all of it. Then tap twice, or swipe, and say only **yes** or **no**. Before the end there is no yes, and a sentence with a yes in it isn't one. A long command, or one full of signs, can't be followed by ear: for those you hear that your phone has it, and only a no works from the glasses.

**So it's always there.** In the Shortcuts app, make an automation: when your glasses connect over Bluetooth, run **Use my glasses**. Then Perch starts with them, even if you had closed it.

**A call you didn't make?** iOS can refuse the microphone to an app in your pocket, but not to a call. If it does, Perch opens one named Perch for as long as you talk. It calls nobody, a tap ends it, and it isn't in your list of calls.

While it's on, two taps mean Perch and not the next song. Press **Stop**, or start your music again, and they're yours.

## On the lens

Only for the ones with a screen.

<img src="pictures/glasses.png" alt="Perch on a lens: a code, ready, what you said, working, a question, done">

**[Try the lens now](https://saitec.github.io/perch/try/glasses/)**, in any browser, with a pretend Mac. Arrow keys and Return are the wristband.

1. In the Meta AI app, turn on Developer Mode. Meta may want to verify who you are first, and it isn't open in every country.
2. On the Mac: Settings, Devices, **Glasses**, **Screen in yours?** A square code appears.
3. Look at it with your glasses on, and say yes to adding Perch. They'll call it unverified: it never went through Meta's review.
4. Open Perch on the glasses. It shows twelve signs. Type them on the Mac.

<img src="pictures/settings-lens.png" width="360" alt="The square to look at, and the field for the twelve signs">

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

Tapping the frame like a music player, starting when Bluetooth connects, and keeping it to one title and one button: that's what [Lucas Hilu](https://x.com/lucashilu76/status/2137020383408574701) found out while building Meta Dot. So is speaking through a call when iOS keeps the microphone. His app talks to ChatGPT, and he hasn't published its code. The projects he links are open: [Dot Watch](https://github.com/jyh1/dot-watch) showed how such a call behaves, and none of their code is in here. The lens follows [Meta's guides for web apps](https://wearables.developer.meta.com/docs/develop/webapps/).
