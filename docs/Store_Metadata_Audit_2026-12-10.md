# Store metadata and campaign-scope audit — 10 December 2026

## Findings

- The proposed title **Save The Baby: Match 3 Game** is 27 characters, within Google Play's 30-character app-name limit.
- The supplied short description was 83 characters, three over Google Play's 80-character limit. The current replacement, **“Endless match-3 puzzle game: follow clues and find baby Ethan.”**, is 62 characters.
- The repository contains 1,050 numbered level files (`level001.json` through `level1050.json`). `configs/game.json` now sets `max_levels` to `0`, the open-ended setting defined by the game schema. The 50-level wording describes the opening campaign only; it is not the campaign limit. New numbered cases extend the same campaign through content updates. Endless means there is no designed final level, not that the installed package contains infinitely many authored files today.
- Android APK/AAB export presets now use version code 15. Version 14 is the last published local Android artifact before this release build. The 12 November version 8 visibility report is a historical snapshot; it must not be treated as current project or rollout state.
- Friend case challenges let players take on the same campaign case separately, then compare results. Friends can exchange lives, and players can compete in weekly Rescue Rallies. This describes the social competition more clearly than an unqualified “multiplayer” label, which could imply simultaneous play.
- The complete match-3 campaign is playable offline, including use of boosters already in the player's tray. Internet access is for optional rewarded ads, real-money purchases, cloud saves, friend challenges, life sharing and weekly rallies; these online features support revenue and social play without making the puzzle campaign online-only.
- Google sign-in/cloud saves, ads, optional in-app purchases, daily rewards, portrait-restoration puzzles, story choices, hints/tutorial settings, and Rocket/Bomb/Thunder specials have corresponding project implementation or release documentation. The copy describes those features in those terms.
- The owner confirms the game is free to download; optional in-app purchases and ads support it. The listing now says “free-to-play” and separately discloses ads and optional purchases.

## Search claim

The title and short description now clearly identify Save The Baby as an endless match-3 puzzle game. This matches the product and gives Play Store searchers the category terms they are using. Search position still needs to be measured in Play Console; visits and installs alone do not establish which query or wording caused discovery.

## Comparable listing review

The current [Lily's Garden listing](https://play.google.com/store/apps/details?id=dk.tactile.lilysgarden) opens with matching, a romantic mystery, and its garden-renovation payoff. [Gardenscapes](https://play.google.com/store/apps/details?id=com.playrix.gardenscapes) quickly pairs match-3 combinations with its story. The revised copy follows that compact pattern: genre and story hook first, then the core puzzle loop and one useful offline benefit. It leaves account, event and other secondary details out of the conversion pitch.

## Production listing is a separate source of truth

This audit corrects project files and the prepared listing copy. The version 8/50-level observation in `docs/testing/Play_Store_Visibility_2026-11-12.md` is retained only as a dated historical record; version 15 is the current Android export configuration. This repository does not publish metadata to Play Console.

## Sources checked in the project

- `configs/game.json`, `levels/level001.json` through `levels/level1050.json`
- `scripts/online/SocialHub.gd`, `scripts/story/ChoiceManager.gd`, `scripts/board/Board.gd`
- `scripts/ui/RewardsHub.gd`, `scripts/ui/PortraitPuzzle.gd`, `scripts/rewards/PortraitGallery.gd`
- `docs/design/Endless_Puzzle_Progression.md`, `docs/design/Continuing_Story.md`, `docs/online-setup.md`, `docs/advertising.md`
- `exports/play-store-listing/listing-en.txt` and the two matching listing copies

Google Play limits and metadata guidance: [Create and set up your app](https://support.google.com/googleplay/android-developer/answer/9859152?hl=en) and [Metadata policy](https://support.google.com/googleplay/android-developer/answer/9898842?hl=en).
