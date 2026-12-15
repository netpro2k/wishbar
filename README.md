<p align="center">
  <img src="docs/images/hero.png" alt="Wishbar: your Steam wishlists, live in the menu bar" width="100%">
</p>

<p align="center">
  <b>A macOS menu bar app that shows your game's Steam wishlist count<br>
  and plays a sound when it goes up.</b>
</p>

<p align="center">
  <a href="../../releases/latest"><b>Download for macOS</b></a> ·
  macOS 14+ · Apple silicon & Intel · Signed & notarized · Free & open source
</p>

---

## Why

Marketing an indie game is a slog. You post, you email, you go to shows, and most days
there's no sign any of it worked. Wishbar puts your wishlist count in the menu bar and makes a
sound every time it goes up, so each wishlist feels like someone noticed. That small dopamine
hit makes the work feel real, and it can be enough to get you through the next post.

<p align="center">
  <img src="docs/images/celebration.gif" alt="The menu bar count rolling up from 2,478 to 2,502, crossing the 2,500 milestone with confetti" width="760">
  <br>
  <sub>🔊 <a href="docs/images/celebration.mp4">Watch it with sound</a></sub>
</p>

## Features

- **Wishlist count in your menu bar**, checked every 5–60 minutes.
- **A sound when wishlists come in**, scaled to the size of the batch.
- **Milestone celebrations** with a fanfare and confetti.
- **Adjustable thresholds** for what gets a sound or a celebration.
- **Saved celebrations** play when you return if you're idle, locked or your display is asleep.
- **Stats** for today, 7 and 30 days, plus a 14-day chart and progress to the next milestone.
- **Keychain storage.** Your Steam key is stored in the macOS Keychain and only sent to Steam.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/popover-dark.png">
    <img src="docs/images/popover-light.png" alt="Wishbar's menu bar popover: wishlist count, daily stats, 14-day chart and next milestone" width="620">
  </picture>
</p>

## Install

1. Download the **Wishbar** zip from the [latest release](../../releases/latest).
2. Unzip it and drag **Wishbar.app** into your Applications folder.
3. Open it. A ♥ appears in your menu bar and the Settings window opens.

Wishbar is signed with a Developer ID and notarized by Apple, so it opens without warnings.

## Setup

Wishbar reads Steam's official wishlist reporting API (`IPartnerFinancialsService`). That API
uses a special **Financial API key**, not your regular publisher Web API key.

1. In Steamworks, go to **Users & Permissions → Manage Groups** and create a new
   **Financial API Group**. ([Steam's docs](https://partner.steamgames.com/doc/webapi/IPartnerFinancialsService))
2. Open the group's page and copy its **Web API key**. (Steam recommends allow-listing your IP
   there too.)
3. In Wishbar's Settings, enter your game's **App ID** (the number in its store URL) and the
   key, then click **Save & Connect**.

For scripting, `Wishbar.app/Contents/MacOS/Wishbar --set-api-key < keyfile` stores the
key in the Keychain without opening the UI.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-dark.png">
    <img src="docs/images/settings-light.png" alt="Wishbar settings: Steam App ID and API key, check interval, sound, fanfare, confetti and idle options" width="520">
  </picture>
</p>

## How it works

- Steam reports wishlist activity **per day** (adds, deletes, purchases, gifts), including a
  partial "today". Wishbar adds up every day since your app's first day of data:
  **outstanding wishlists = adds − deletes − purchases − gifts**.
- Past days are cached in `~/Library/Application Support/Wishbar/`. Each check only re-fetches
  today and the last few days.

## Build from source

Requires Xcode 16 / Swift 5.10+ on macOS 14+.

```sh
scripts/build-app.sh --install    # builds build/Wishbar.app, copies it to ~/Applications and launches it
scripts/render-assets.sh          # regenerates the README images, GIF/MP4 and app icon
NOTARY_PROFILE=<profile> scripts/release.sh   # universal, signed, notarized zip in dist/
```

---

<p align="center">
  <a href="https://store.steampowered.com/app/5691830/Loose_Ends_A_Space_Station_Wiring_Game/?utm_source=github&amp;utm_medium=web&amp;utm_campaign=wishbar">
    <img src="docs/images/loose-ends-capsule.jpg" alt="Loose Ends: A Space Station Wiring Game" width="460">
  </a>
</p>

<h3 align="center">Made while making <a href="https://store.steampowered.com/app/5691830/Loose_Ends_A_Space_Station_Wiring_Game/?utm_source=github&amp;utm_medium=web&amp;utm_campaign=wishbar">Loose Ends</a></h3>

<p align="center">
  We built Wishbar for ourselves while marketing <b>Loose Ends: A Space Station Wiring Game</b>.<br>
  In the game, you wire up a space station after the install crew leaves 1,774 cables unconnected.<br><br>
  If you like Wishbar and are into tidy-up games, consider wishlisting our game:<br>
  <a href="https://store.steampowered.com/app/5691830/Loose_Ends_A_Space_Station_Wiring_Game/?utm_source=github&amp;utm_medium=web&amp;utm_campaign=wishbar"><b>♥ Wishlist Loose Ends on Steam</b></a>
</p>

---

<sub>MIT licensed · © 2026 SOL3 Games · Not affiliated with Valve. Steam and Steamworks are trademarks of Valve Corporation.</sub>
