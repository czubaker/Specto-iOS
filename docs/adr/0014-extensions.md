# ADR 0014: Extensions — User-Managed Web Extensions

**Date:** 2026-04-03  
**Status:** Accepted

## Context

Kaset did not have a way to install or manage WebKit web extensions. The app already relied on WebKit for authentication and DRM playback, but users could not:
- Add their own WebKit-compatible extensions.
- Toggle extensions on or off without editing app code.
- Open extension-provided options or popup pages from the native settings UI.

## Decision

Add user-managed **Extensions**, backed by `ExtensionsManager`:

1. **Empty by default** — no extensions are pre-installed; the manager starts with an empty list.
2. **User-added only** — users select an extension directory via a macOS open panel.
3. **Copied into app storage** — Kaset clones the selected extension into `~/Library/Application Support/Kaset/ManagedExtensions/` so it can load a stable local copy.
4. **Persisted metadata** — the extension list is stored as JSON in `~/Library/Application Support/Kaset/extensions.json`, including the copied folder path plus any options or popup page metadata derived from `manifest.json`.
5. **Toggle, configure, and remove** — each extension can be enabled/disabled, removed, or opened in an options sheet from the Extensions settings tab when the extension exposes a supported page.
6. **Loaded at launch** — `WebKitManager.loadExtensions()` reads `ExtensionsManager.resolvedURLs()` and calls `WKWebExtension(resourceBaseURL:)` for each enabled entry.

A new **Extensions** tab is added to the Settings window (`ExtensionsSettingsView`). No extension is bundled or loaded automatically by the app.

## Architecture

```
ExtensionsManager (singleton, @MainActor @Observable)
  ├── extensions: [ManagedExtension]  persisted to extensions.json
  ├── resolvedURLs() -> [(id, URL)]   resolves copied extension directories
  ├── addExtension(at:)               copies files, reads manifest.json, stores metadata
  ├── removeExtension(id:)
  └── toggleExtension(id:)

WebKitManager
  ├── loadExtensions()  iterates ExtensionsManager.resolvedURLs(), loads via WKWebExtensionController
  └── KasetWebExtensionHost exposes playback WebViews as WKWebExtension tabs/windows

ExtensionsSettingsView
  └── renders manager.extensions, calls add/remove/toggle
```

### ManagedExtension model

| Field | Type | Purpose |
|---|---|---|
| `id` | String (UUID) | Stable identifier |
| `name` | String | Display name (from manifest.json or directory name) |
| `isEnabled` | Bool | Whether to load at next launch |
| `relativePath` | String | Relative path to the copied extension inside `ManagedExtensions/` |
| `optionsPath` | String? | Relative path to an extension-provided options page, when present |
| `popupPath` | String? | Relative path to an extension-provided popup page, when present |
| `localBookmark` | Data? | Optional security-scoped bookmark for the copied local folder |

### Playback WebView hosting

WebKit extension injection is not driven by `WKWebViewConfiguration.webExtensionController` alone. WebKit also asks the containing app for browser-like tabs and windows, and `WKWebExtensionTab.webView(for:)` is the seam that lets extension content injection and tab-scoped APIs resolve the target `WKWebView`. Kaset does not expose browser tabs in its product UI, so `KasetWebExtensionHost` provides a small internal tab/window model for the two long-lived playback surfaces:

- `SingletonPlayerWebView` (`music.youtube.com`) registers as the music playback tab.
- `YouTubeWatchWebView` (`www.youtube.com/watch`) registers as the YouTube video playback tab.

The host is intentionally an adapter around existing singleton playback WebViews rather than a new owner of playback lifecycle. Playback services still own loading, teardown, and navigation; the host only supplies WebKit extension tab/window identity and forwards navigation property changes.

### Reaching every player (2026-12-03)

Two things kept a loaded extension from doing its work, both without any error. They were measured on the iPhone app (ADR-0066) and sit in code the Mac shares.

- **Signed-out playback.** A signed-out viewer's player runs in a store that keeps nothing (`AuthService.shouldUseCookieFreePlaybackDataStore`). WebKit treats a non-persistent store as private browsing and keeps an extension out of it unless its context says `hasAccessToPrivateData`: content scripts are not injected and blocking rules are not attached. `WebKitManager` now sets it for every extension it loads. The permission review already tells the user what the extension reads and changes; which of Specto's stores the page happens to live in is not something the user chose.
- **The window comes with the extensions, not with the first player.** The host used to open its window when the first playback web view registered. uBlock Origin Lite's Safari build reloads all its blocking rules the first time a window gains focus (its workaround for [webkit.org/b/300236](https://bugs.webkit.org/show_bug.cgi?id=300236)), and WebKit needs a while to take a hundred thousand rules in again: about half a minute in a simulator. Until then none of them are in force, so the first video played without the network rules. `SpectoWebExtensionHost.presentWindow()` now shows the window, empty, as soon as extensions have loaded, and that window stays when the last player goes. A page created after the reload has the rules from its first request. Since the extension has an address that stays (below), the reload takes the file WebKit built before, and costs a compilation only when the rules have changed.

### Rule files WebKit never finished (2026-12-04)

WebKit compiles an extension's `declarativeNetRequest` rules into one file in the extension's storage, `DeclarativeNetRequestContentRuleList.data`: about 117 MB for uBlock Origin Lite. It writes the new file beside the old one under a temporary name (`ContentRuleList` and six random characters) and renames it when it is done. A process that ends meanwhile leaves the unfinished file there, and WebKit never removes it. That window was wide: at every launch WebKit compiled uBlock's rules three times over (91 MB, 91 MB, 117 MB; a minute and more each in a simulator), until the extension got an address that stays (next section). An iPhone simulator that tests had restarted often held fifty such files, 3.3 GB of the app's storage, and the Mac's debug containers held a few.

`UnfinishedRuleListFiles` removes them when `WebKitManager` starts: regular files of exactly that name, in an extension's directory under `Library/WebKit/WebExtensions` (a sandboxed Mac app) or `Library/WebKit/<bundle id>/WebExtensions` (iPhone, iPad), that nothing has written to for an hour. The hour is for a second copy of the app that may be compiling right now; the file it is writing was touched moments ago. The removal runs off the main thread and beside the loading of the extensions, not before it.

### An address that stays, under Safari's scheme (2026-12-04)

`WKWebExtensionContext.baseURL` is where an extension's pages and files load from, and the origin it runs as. Left alone, WebKit makes one up for every context: `webkit-extension://` and a random identifier. Setting `uniqueIdentifier`, which Specto did, keeps the extension's storage in one place but does not touch the address, so every launch gave an extension a new origin (`LastSeenBaseURL` in the extension's `State.plist` changed each time), under a scheme no extension knows.

uBlock Origin Lite tells Safari from Chrome by that scheme (`runtime.getURL('')` starting with `safari-web-extension:`). In Specto it took the host for Chrome, although the add-on Specto installs is its Safari build:

- It turned strict blocking on, which it leaves out in Safari because WebKit cannot run it ([webkit.org/b/298199](https://bugs.webkit.org/show_bug.cgi?id=298199)). Those rules are session rules: WebKit forgets them when the app quits and uBlock adds them again at every launch, and each carries the extension's address.
- It skipped what it does to get around WebKit's bugs: leaving `scripting.insertCSS` alone in subframes ([webkit.org/b/262491](https://bugs.webkit.org/show_bug.cgi?id=262491)) and registering its procedural cosmetic filters the way Safari needs.

WebKit compiles all of an extension's rules into one file and keeps a hash of the rules it compiled (`LastLoadedDeclarativeNetRequestHash`); it takes the file again only when the rules at hand hash the same. With session rules that came and went they never did. Measured in an iPhone simulator (iOS 27.2, uBlock Origin Lite 2026.1127.1828), every launch compiled three times, six minutes in all:

1. the rules as they are at launch, without the session's (90.6 MB; the hash saved by the launch before was of the rules with them);
2. the same rules again, for uBlock's forced reload at the first window focus (previous section), asked for before the first compilation had saved its hash. WebKit does not notice that it is compiling the same rules twice;
3. the rules with the session's (116.7 MB), whose hash differed from launch to launch because the address in them did.

The Mac app did the same: the compiled file in its container was rewritten at every launch.

`WebExtensionAddress` now gives every extension `safari-web-extension://<Specto's ID for it>/`, set together with `uniqueIdentifier` before the context loads. WebKit takes such an address only after `WKWebExtension.MatchPattern.registerCustomURLScheme` has registered the scheme; without that, setting it stops the app.

With it, in the same simulator: the first launch compiled twice (steps 1 and 2, once only, since the saved hash was of the old rules), and the launches after it did not compile at all. The extension's background page was up four seconds after launch instead of a minute and more, and eight seconds after a video's page had loaded a request to a blocked tracker failed, a request to YouTube went through, and an image under one of uBlock's redirect rules came back as the extension's own `1x1.gif`, so the extension's files load from the new address.

An open question (review, 2026-12-04): the address is the same at every launch **and different for every install**, since Specto's ID for an extension is a UUID made when it is installed. A page can learn the address of an extension that serves it a file of its own, as uBlock's redirect rules do, so YouTube could tell one install from another across launches by it, also in the store that keeps no cookies. WebKit's own address, new at every launch, did not allow that, and it is what cost the rebuilds. An address made from what the extension is (the add-on's kind, the same for everyone) would keep the rule file and tell nothing apart; it needs a run on a device to see that WebKit still takes the file it built. Until then this is a known cost of an installed add-on.

What this changes for an extension:

- Its origin is the same at every launch. WebKit moves the extension's local storage to the new address once (it did so at every launch before).
- It sees Safari's scheme. Specto hosts extensions in WebKit, so an extension that asks is given the answer that fits the engine it runs in.
- `<all_urls>` covers the scheme, as it covered `webkit-extension`.
- uBlock keeps the content scripts it registered under the old address until its next update registers them again; they work as before.

Not looked into: whether WebKit should skip a compilation of rules it is already compiling. That is WebKit's to fix; with an unchanged rule set it no longer matters here.

## Consequences

- **Positive**: Users have full control — they can install any WebKit-compatible extension, custom content scripts, privacy tools, and similar tooling.
- **Positive**: No extension is loaded by default — the app has zero implicit behavioural dependencies on a third-party codebase at runtime.
- **Positive**: Copying extensions into app storage avoids depending on the original import location remaining available.
- **Positive**: Extension options and popup pages can be surfaced through the native settings flow when available.
- **Positive**: Playback WebViews are exposed through a focused WebKit tab/window adapter, concentrating extension-hosting behaviour in one module instead of spreading `WKWebExtensionTab` protocol details across player views.
- **Negative**: Imported extensions are snapshots; if the original source folder changes, users must re-import it to pick up updates.
- **Negative**: Changes require a restart (no public unload API on `WKWebExtensionController`). The UI communicates this clearly.

## Alternatives Considered

- **Keep the app without extension support**: Rejected — users need a supported path for content scripts, privacy tools, and similar WebKit extensions.
- **Load extensions directly from the user-selected folder**: Rejected — copied local storage is more reliable than depending on ongoing access to an arbitrary external directory.
- **Reload extensions in-process without restart**: Not possible with the current `WKWebExtensionController` public API.
