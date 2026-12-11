# ADR-0074: A signed-in viewer's shorts play without the account on iPhone and iPad

## Status

Accepted on 2026-12-11. Measured and seen on a real iPhone, signed in: the first short of the
feed starts and plays round. Swipes, taps and other shorts were not watched there.

## Context

The Shorts pager came to the phone on 2026-12-11. In the simulator, as a guest, it played. On
the phone, signed in, every short stood still under a play mark, and Play did nothing.

A trace and a probe on that phone (docs/mobile.md, "Why a signed-in viewer's shorts play without
the account") found:

- The app's own player has no stream for a short: YouTube's `IOS` client gives no HLS manifest
  for them. Shorts play in YouTube's web player.
- With the account's cookies YouTube answers every form of a short's watch address with
  `303 → http://www.youtube.com/shorts/<id>`. Without the sign-in cookies it answers `200` with
  the watch page.
- The web player's navigation rules admit the watch page of the expected video and nothing
  else, so the redirect was cancelled and the load reported as failed.

Ways to play the short:

1. **Follow YouTube to its Shorts page.** It is another page with another player
   (`#shorts-player`) inside a feed of its own. About thirty places in the page scripts and
   their styles are written for the watch page's `#movie_player`, they are shared with the Mac,
   and the only session that shows the Shorts page is a signed-in one on a real device.
2. **Change the video inside a watch page that is already loaded.** The phone does this from one
   short to the next, and it needs no navigation. It has no answer for the first short, which
   has no page to be changed in.
3. **Load the watch page without the account's cookies**, in the store a signed-out viewer's
   videos play in. YouTube gives the watch page there, and that path was the one already seen
   working in the simulator.

## Decision

The third. On iOS the navigation rules recognise the redirect to the expected video's Shorts page
(`WebPlaybackDocumentGeneration.isShortsPage`), refuse it as before and tell
`ShortsPageRedirect`, which starts the same video again in the cookie-free store once the
refused load has been reported. `ShortsFeedPlayback.playsSignedOut` then makes the feed start
its shorts there at once, until the account changes. The Mac's rules are untouched.

## Consequences

- Shorts play for a signed-in viewer, in the feed and wherever else a short is opened as a video.
- YouTube counts nothing the account watched in Shorts: no history, nothing for the feed to learn
  from. A short YouTube shows only to a signed-in viewer does not start.
- Likes, comments, Subscribe and Watch Later stay the account's: they go through the API.
- Going between a short and a song or a video that plays in the web player rebuilds the web view,
  since the two use different stores.
- The first short of a launch is loaded twice: once to meet the redirect, once without cookies.
  On the phone that took 0.2 s before the second load began.
- If YouTube starts redirecting a signed-out viewer too, shorts stand still again; the redirect
  is then left alone, as there is no third store to try.
- The Mac app goes through the same rules with the same cookies. Whether its Shorts stand still
  for a signed-in viewer was not looked at.
- Playing on the Shorts page itself, with the account, is what would bring the history back. It
  is the first way above and is not built.
