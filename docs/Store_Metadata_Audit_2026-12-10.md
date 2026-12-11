# Store metadata and campaign-scope audit — 10 December 2026

## Findings

- The proposed title **Save The Baby: Match 3 Game** is 27 characters, within Google Play's 30-character app-name limit.
- The supplied short description was 83 characters, three over Google Play's 80-character limit. The current replacement, **“Endless match-3 puzzle game: follow clues and find baby Ethan.”**, is 62 characters.
- The repository contains 1,050 authored level files (`level001.json` through `level1050.json`). `configs/game.json` sets `max_levels` to `0`; `LevelManager` now generates deterministic puzzle cases after level 1050 and the campaign map previews the next 49 cases beyond the unlocked frontier. The 50-level wording describes the opening only. The authored story currently ends at level 1050; later generated puzzles do not yet add story scenes.
- Android APK/AAB export presets now use version code 16. The checked-in version 15 APK/AAB are prior local build artifacts, not proof of a Play rollout. The 12 November version 8 visibility report is a historical snapshot; it must not be treated as current project or rollout state.
- Friend case challenges let players take on the same campaign case separately, then compare results. Friends can exchange lives, and players can compete in weekly Rescue Rallies. This describes the social competition more clearly than an unqualified “multiplayer” label, which could imply simultaneous play.
- Starting campaign levels and using tray boosters require an internet connection. Ads, cloud saves, friend challenges, life sharing and weekly rallies also use online services; ad availability is not guaranteed by connectivity.
- Google sign-in/cloud saves, ads, optional in-app purchases, daily rewards, portrait-restoration puzzles, story choices, hints/tutorial settings, and Rocket/Bomb/Thunder specials have corresponding project implementation or release documentation. The copy describes those features in those terms.
- The owner confirms the game is free to download. The prepared listing copy focuses on the game and does not add an ads or purchases sentence; Play Console declarations remain the source for monetization disclosures.

## Search claim

The title and short description now clearly identify Save The Baby as an endless match-3 puzzle game. This matches the product and gives Play Store searchers the category terms they are using. Search position still needs to be measured in Play Console; visits and installs alone do not establish which query or wording caused discovery.

## Comparable listing review

The current [Lily's Garden listing](https://play.google.com/store/apps/details?id=dk.tactile.lilysgarden) opens with matching, a romantic mystery, and its garden-renovation payoff. [Gardenscapes](https://play.google.com/store/apps/details?id=com.playrix.gardenscapes) quickly pairs match-3 combinations with its story. The revised copy follows that compact pattern: genre and story hook first, then the core puzzle loop. It leaves account, event and other secondary details out of the conversion pitch.

## Production listing is a separate source of truth

This audit corrects project files and the prepared listing copy. The version 8/50-level observation in `docs/testing/Play_Store_Visibility_2026-11-12.md` is retained only as a dated historical record; version 16 is the current Android export configuration. This repository does not publish metadata to Play Console.

## Sources checked in the project

- `configs/game.json`, `levels/level001.json` through `levels/level1050.json`, `tools/CampaignLevelBuilder.gd`, `scripts/managers/LevelManager.gd`
- `scripts/online/SocialHub.gd`, `scripts/story/ChoiceManager.gd`, `scripts/board/Board.gd`
- `scripts/ui/RewardsHub.gd`, `scripts/ui/PortraitPuzzle.gd`, `scripts/rewards/PortraitGallery.gd`
- `docs/design/Endless_Puzzle_Progression.md`, `docs/design/Continuing_Story.md`, `docs/online-setup.md`, `docs/advertising.md`
- `exports/play-store-listing/listing-en.txt` and the two matching listing copies

Google Play limits and metadata guidance: [Create and set up your app](https://support.google.com/googleplay/android-developer/answer/9859152?hl=en) and [Metadata policy](https://support.google.com/googleplay/android-developer/answer/9898842?hl=en).
