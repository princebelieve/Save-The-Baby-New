# Contextual feature discovery

The campaign map has no feature offer parked above its navigation. Instead, the game can present one full-screen feature spotlight at a time after the map opens and its map tutorial is complete. Each screen names a real feature, explains its current benefit, shows relevant progress or rewards, has a close control, and links directly to the feature. Closing a screen snoozes that specific opportunity for three hours (daily case prompts for twelve hours); an unrelated eligible opportunity can follow. A visit is capped at seven spotlights.

When a selected case begins a new story episode, the story dialogue itself opens before the level briefing. The chapter card does not gate it behind a "follow the lead" action. A close button at the top lets the player skip the current story and proceed. Feature spotlights also arrive one screen at a time: dismissing one plays its close sound and brings in the next eligible screen with its own entrance sound. Screens have no carousel position or sequence number.

## Existing opportunities

1. An active, timed evidence restoration challenge, followed by an earned challenge that is about to expire.
2. An unclaimed supply earned from a field objective.
3. The daily case stamp and streak reward when the player has not yet won a case today.
4. Low lives: guests are shown the sign-in benefits for adding friends and requesting lives, while signed-in players can ask accepted friends. Both routes also show the life timer and link to life options.
5. A guest social introduction after level 5 and at later five-level milestones, explaining friend requests, life exchanges, same-case challenges, and the Weekly Rescue Rally.
6. Progress toward the existing weekly daily-stamp bonus.

These screens only surface actions and rewards already implemented. They do not claim a seasonal event or create a fake entry point. Level-result screens continue to provide their immediate retry tools, including tray boosters, +5 moves, coins, and rewarded-video options when available. The earned restoration invitation remains attached to a qualifying clear.

## Visual and interaction rules

- One centered, dimmed full-screen modal per opportunity; no persistent footer promotion on the map.
- A distinct piece of relevant art, concise benefit copy, and a visible primary action.
- A close control is always available. A secondary action appears only when there is a useful second destination.
- Daily and weekly screens show stamp progress. Low-life screens show remaining lives and regeneration time.
- Snoozing is per opportunity key, so a dismissed daily card does not hide a newly earned restoration challenge.
- The rewards/activity and account screens remain reachable from the permanent bottom navigation.

## Validation limits

Godot startup and script parsing can catch code errors, but they do not prove phone layout quality, network state handling, social eligibility, ad inventory, or player response. Inspect the campaign map and each spotlight on representative Android screen sizes before publishing. No APK or AAB is produced as part of this change.
