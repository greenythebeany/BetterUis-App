# AGENTS.md – BetterUis App (Android + iOS)

Instructions for any AI coding agent (Claude Code, Codex/ChatGPT, Copilot, …)
working in this repository. Read this file first, then the private notes below.

## Start here
1. Read `../BetterAis/docs/agent-notes.local.md` if it
   exists: the maintainer's working rules and the current state of work for
   both repos (not in git, never commit it).
2. `git status` and `git log --oneline -10`.
3. When you stop, add a short entry to the "Handoff log" in that file:
   what you did, what is left, anything half-done.

## What this is
Flutter app: a WebView (`flutter_inappwebview`) on UIS (is.stuba.sk) that
injects the BetterUis extension's content scripts and styles
(`greenythebeany/BetterUis`, local clone `../BetterAis`).

- `lib/main.dart` – app entry, colours (`kAccent`, `kBrand`).
- `lib/src/home_page.dart` – WebView, bar colours, loading overlay, downloads
  (Android MethodChannel `betteruis/download`), update banner, notifier start.
- `lib/src/injection.dart` – builds the UserScripts; `_mainJs` order must
  follow the extension's `manifest.json` (`hosts.js`, `logos.js` first).
- `lib/src/loading_screen.dart` – animated loading screen.
- `lib/src/notifier.dart`, `updater.dart` – Android only (workmanager
  notifications, APK updates from GitHub releases); guarded with
  `Platform.isIOS`.
- `assets/js/app_settings.js` – settings button in the page header.
- `assets/ext/` – copied extension files (`tool/sync_extension.sh <extension dir>`);
  add new extension files to its FILES list.
- `docs/ios-sideload.md` – iPhone install guide (also on the website).

## Build
No Flutter SDK on the maintainer's PC – everything builds in GitHub Actions
(`.github/workflows/build.yml`): job `apk` (ubuntu, signed with repo secrets)
and job `ipa` (macOS, unsigned IPA for Sideloadly/AltStore). Run it with
`gh workflow run build.yml --ref <branch>`; a `v*` tag attaches APK + IPA to
the release. Releases are marked pre-release. After a release, bump
`APP_APK_VERSION` in the extension repo's `site/src/config.js`.

## Rules
- Match existing style; no new packages without being asked.
- Never commit the signing keystore or its password, tokens or passwords.
- Commit or push only when the maintainer says so, each time.
