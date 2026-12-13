> [!IMPORTANT]
> **This repository has moved.** The iPhone, iPad and Apple Watch apps now live in
> [czubaker/Specto](https://github.com/czubaker/Specto), next to the Mac app, with this
> repository's full history. This one is archived; its 0.1.0 and 0.1.1 releases stay here.

<p align="center">
  <img src="docs/images/icon.png" alt="Specto icon" width="128" height="128">
</p>

<h1 align="center">Specto for iPhone, iPad and Apple Watch</h1>

<p align="center">
  A native app for YouTube and YouTube Music on iOS, iPadOS and watchOS.<br>
  Built with Swift and SwiftUI, designed for Liquid Glass.
</p>

<p align="center">
  <a href="https://github.com/czubaker/Specto-iOS/releases/latest"><img src="https://img.shields.io/github/v/release/czubaker/Specto-iOS?label=release" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/iOS%20%7C%20iPadOS-26.1%2B-blue" alt="iOS and iPadOS 26.1 or later">
  <img src="https://img.shields.io/badge/watchOS-26%2B-blue" alt="watchOS 26 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
</p>

---

Specto is [a Mac app for YouTube and YouTube Music](https://github.com/czubaker/Specto). This is the same client for the devices you carry: an iPhone and iPad app with the Apple Watch app inside it. It signs in with your own Google account on Google's own page, so your subscriptions, library, recommendations and Premium work as they do on the web, without the web page around them.

> *Specto* is Latin for "I watch".

> [!NOTE]
> This is an early release. Specto runs on its maintainer's iPhone, signed in. The iPad and Apple Watch apps have run only in Apple's simulators so far. [What works and what doesn't yet](#what-works-and-what-doesnt-yet) is the honest list.

## Features

### YouTube

- **Your tab bar** — Home and Search are always there; the two places between them are yours to fill: Subscriptions, Watch Later, Liked Videos, Playlists, History or You. Your account, its library and Settings are behind the round account button on every tab.
- **A video's page that gets out of the way** — it lies over the tabs with chapters, the description, comments with replies, and Up Next. Drag the video down and it lands in the mini player, where it keeps playing while you browse.
- **Controls made for touch** — tap to show them, double-tap a side to jump ten seconds, hold for double speed, swipe up for full screen. The time line shows chapter marks and the parts SponsorBlock will skip.
- **Picture in Picture, AirPlay, and playback in the background** and on the lock screen, with Now Playing controls.
- **Playback speed, captions, video quality and audio tracks** for dubbed videos.
- **Channels, playlists, History, Watch Later and Liked Videos**, with Like, Add to Playlist, Play Next, Add to Queue and Share where you expect them.
- **Two players behind one set of controls** — YouTube's web player plays everything YouTube plays. Where YouTube offers a plain stream, Specto's own player takes over: no ads in the stream, and Picture in Picture that starts by itself when you leave the app. You can switch the own player off.

### YouTube Music

- **Home, Library and Search**, with albums, artists, playlists and Liked Music.
- **A queue you arrange** — Play Next, Add to Queue, Shuffle.
- **A song's own page** with a square cover, or the mini player while you go on browsing: your choice.
- **Skip Non-Music Parts** of music videos.

### Fewer interruptions

- **SponsorBlock is built in.** Choose which parts of videos to skip. Specto asks [SponsorBlock](https://github.com/ajayyy/SponsorBlock) for them by a short prefix of the video ID's hash, so the server doesn't learn which video you are watching.
- **Ad blocking, only when you want it.** Settings offers [uBlock Origin Lite](https://github.com/uBlockOrigin/uBOL-home), the project's own build for Safari, unchanged. Specto downloads it from its official release when you turn it on, shows you what it may access before it runs, keeps it up to date, and removes it completely when you turn it off.

### iPad

- The tabs become a **sidebar**.

### Apple Watch

- **Signs in through your iPhone**: no typing a password on a watch.
- **Loads over its own connection** — Home, Subscriptions, Watch Later, History and Search work with the iPhone out of reach.
- **Plays the sound** of videos YouTube offers as a plain stream, with the system's Now Playing screen as its controls.
- **Play on iPhone** for everything else, and for the picture.

### Private by design

Specto has no analytics and no telemetry. You sign in on Google's own page inside the app, and your session stays on your devices, in Specto's own sandbox. The Watch gets its copy from your iPhone directly and keeps it encrypted. Nothing is sent anywhere except to the services the app works with: YouTube and Google, SponsorBlock for the parts to skip if you leave that on, and GitHub for the ad blocker and its updates if you install it.

## Requirements

- iOS or iPadOS 26.1 or later; watchOS 26 or later for the Watch app
- A Google account for your subscriptions, library and recommendations; a YouTube Premium or YouTube Music Premium subscription works as it does on the web
- To install: a Mac with Xcode 27 or later and an Apple account (a free one is enough)

## Installation

Specto is not on the App Store and can't be: the App Store doesn't accept a client like this one. You install it yourself, signed with your own Apple account.

### From source, with Xcode

```bash
git clone https://github.com/czubaker/Specto-iOS.git
cd Specto-iOS
```

Put your Apple developer team (Xcode → Settings → Accounts) and a bundle ID of your own in `Config/Local.xcconfig`, which git ignores:

```
DEVELOPMENT_TEAM = ABCDE12345
SPECTO_BUNDLE_ID = com.example.Specto
```

Pair your iPhone or iPad with the Mac once, by cable, and turn on Developer Mode on it. Then:

```bash
Scripts/install-device.sh    # build, sign, and install on the paired device
```

The first time, the device refuses to open the app until you trust the developer under **Settings → General → VPN & Device Management**. After the first install the script reaches the device over the local network too, so no cable is needed.

With a free Apple account the app runs for seven days from the day its signing profile was made, and then refuses to open. `Scripts/install-device.sh --renew` gets a new profile and installs again, which starts the seven days afresh and keeps the app's data; without `--renew` Xcode signs with the profile it has, and an install adds no days until that one has run out. A paid developer account makes it a year.

### From the release

Each [release](https://github.com/czubaker/Specto-iOS/releases/latest) carries `Specto-<version>.ipa`. It is **not signed**, so a device won't open it as it is: sign it with your own Apple account using a sideloading tool such as AltStore, SideStore or Sideloadly. The maintainer installs from source; installing the `.ipa` this way has not been tried yet.

## What works and what doesn't yet

In use on an iPhone, signed in: Home, playing videos and music, the video's page and the mini player, channels, pull to refresh, installing the ad blocker.

Checked only in the simulators, signed out: the iPad layout, the Apple Watch app, Picture in Picture of Specto's own player, background and lock-screen playback, SponsorBlock's skips, the ad blocker blocking ads.

Not checked yet: Picture in Picture of the web player, Picture in Picture starting by itself on leaving the app, the link between a real iPhone and a real Apple Watch, the ad blocker on a signed-in account.

Known limits:

- **Specto's own player works for only some videos.** YouTube offers a plain stream for a part of its videos; the rest play in the web player. What the own player plays doesn't reach your watch history yet.
- **The Apple Watch plays only those videos**, sound only. It has no web player to fall back on, so for the others it offers Play on iPhone.
- **Lyrics, Ask, live chat and notifications** from the Mac app don't have screens here yet.

## Building and contributing

You need Xcode 27 or later.

```bash
Scripts/build-mobile.sh                # the iPhone and iPad app, with the Watch app inside, for the simulator
Scripts/build-mobile.sh SpectoWatch    # the Watch app alone
Scripts/package-ipa.sh                 # the unsigned .ipa a release carries
swift test --skip SpectoUITests --no-parallel   # the unit tests of the shared code
```

This repository carries the Mac app's sources too, in `Sources/Specto`: the mobile apps compile its YouTube and YouTube Music clients, its sign-in and its player instead of having copies of their own, so a fix to a parser or the player reaches every device. The apps themselves are in `Sources/SpectoMobile`, `Sources/SpectoWatch` and `Sources/SpectoMobileShared`.

- [docs/mobile.md](docs/mobile.md) — how to work on the mobile apps: layout, simulators, devices, the players, motion, ad blocking.
- [ADR-0066](docs/adr/0066-iphone-ipad-and-apple-watch.md) — why they are built this way, what YouTube refuses, and what has been checked.
- [CONTRIBUTING.md](CONTRIBUTING.md) — coding guidelines and how changes are reviewed.

## Credits

Specto began as a fork of **[Kaset](https://github.com/sozercan/kaset)** by Sertaç Özercan and builds on its foundations: the YouTube Music client, the WebKit playback engine, and much more. Thank you.

Some features are adapted from **[Kaset Plus](https://github.com/Yoddikko/kasetPlus)** by Yoddikko. Skipped parts come from **[SponsorBlock](https://sponsor.ajay.app)**'s community, and ad blocking is **[uBlock Origin Lite](https://github.com/uBlockOrigin/uBOL-home)**. See [NOTICES](NOTICES.md) for third-party licenses.

## License

Specto is released under the [MIT License](LICENSE).

## Disclaimer

Specto is an unofficial app and is not affiliated with, endorsed by, or sponsored by Google or YouTube. "YouTube" and "YouTube Music" are trademarks of Google LLC.
