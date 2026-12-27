# Your own web app

One small page, and a meeting place where it finds your Mac. Perch comes with a shared one, at [`perch.perch-link.workers.dev`](https://perch.perch-link.workers.dev), run by Perch's author. You don't have to do anything for it.

Would you rather trust only yourself? Run your own, on your own Cloudflare account, free.

[![Deploy to Cloudflare](https://deploy.workers.cloudflare.com/button)](https://deploy.workers.cloudflare.com/?url=https://github.com/saitec/perch/tree/main/Web)

1. Press the button and sign in. Leave the names as they are.
2. Copy the address, like `https://perch.you.workers.dev`.
3. In Perch on your Mac: Settings, Phones, **Change**. Perch opens the address and checks that it's really a Perch.
4. Press **Add a phone** and scan the code.

<img src="pictures/settings-phones.png" width="360" alt="The Phones page, with your web app's address at the bottom">

Moving to another address later? Copy it, press **Change**, and add your browsers again. The iPhone app needs that too, to find your Mac from far away.

## From the command line

```bash
cd Web && npm install && npx wrangler deploy
```

And if you'd rather type than paste:

```bash
defaults write studio.perch.mac web https://perch.you.workers.dev
```

## Keeping it new

With the button, Cloudflare makes a copy of the `Web` folder in your GitHub and updates the page when that copy changes. With a fork of the whole repository, put a `CLOUDFLARE_API_TOKEN` in its secrets, and every push to `main` puts the page up again.

## What it costs

It fits in Cloudflare's free plan. The line sleeps while nobody talks, so it costs nothing to leave open.

## What it can see

That a Mac and a guest are talking, when, how much, and from which addresses. Not a word of it. [How that works](protocol.md)

Whoever runs the address could change the page, and a changed page could take a browser's key. At the shared address that's Perch's author. If you'd rather not trust anybody, run your own. Perch accepts only `https`, and it calls nobody until you add a phone.
