# Save The Baby â€” Game and Production Plan

## 1. Product vision

Save The Baby is a free-to-play, story-led endless match-3 puzzle game built around David's continuing search for Ethan. Levels 1–50 are the opening stretch of the same campaign, not a separate game or a fixed endpoint. The current source contains 1,050 numbered levels and `max_levels` is 0, so future numbered content extends the campaign without changing a ceiling. Gameplay reviews and improvements apply across the campaign, including the opening levels. The campaign keeps expanding with new chapters, locations, mechanics, events, and level packs.
 
The game should feel approachable in a single level and rewarding over a long progression: clear goals, satisfying matches and cascades, expressive powerups, steadily introduced hazards, story scenes with meaningful context, and rewards that make progress visible.

The project also aims to build a reusable Match-3 engine. Save The Baby is its first game. The engine and content pipeline should support extensive future content without requiring an engine rewrite for every new level or chapter.

## 2. Player promise and core loop

The player follows David as he investigates Victorâ€™s kidnapping, gathers evidence, faces Victorâ€™s traps, reaches the factory, and works toward rescuing Ethan. The opening offers three approachesâ€”call the police, trace the signal, or go alone. These choices shape scenes, dialogue, presentation, and the kind of investigation or hazards emphasized. They are not three permanently separate 50-level campaigns. The main campaign can reconverge at shared story milestones, while later chapters can revisit the consequences of earlier choices.

The repeatable level loop is:

1. Enter a level with a story or mission context and a set of objectives.
2. Swipe between adjacent tiles to make a legal swap.
3. Match three or more pieces, trigger special pieces and cascades, and resolve gravity/refills.
4. Make progress toward the levelâ€™s objectives within its move or timer limit.
5. Win or fail; award configured results, update progress and save, then offer retry, map progression, or the next story beat.

Level goals can include collecting evidence and mission items, clearing obstacles, opening routes, defusing threats, earning a target score, or completing a rescue-related objective. A level may combine objective types when it remains understandable and fair.

## 3. Campaign and content scale

### Original opening-campaign target (Version 1.0 planning)

Version 1.0 targets 50 carefully authored levels as the opening campaign pack, with the rescue story reaching Victorâ€™s factory and a boss-style confrontation at level 050. The map presents six locations: Amaraâ€™s Home (001â€“008), Village Road (009â€“015), Technicianâ€™s Office (016â€“022), Police Station (023â€“030), Forest Path (031â€“040), and Victorâ€™s Factory (041â€“050). Use a small number of guided tutorials at the moment each mechanic appears, then give players regular practice levels; a chapter is not itself a tutorial. Teach rockets at level 4, bombs at level 6, and thunder at level 8 before their first use. Fifty is a launch milestone, not a maximum level count; future chapters and level packs continue the quest.

The three opening approaches establish distinct story presentation and can change selected scenes, dialogue, evidence framing, and level dressing. The first release should keep the playable campaign achievable by sharing the central progression and introducing controlled variations, rather than multiplying the initial content workload into three complete 50-level tracks.

### Continuing campaign

The original 50 levels were the first development and validation pack, never a hardcoded campaign or story ending. The current source contains levels 1–1,050. Clearing the latest available level returns to the campaign map with a continuation message. New level files extend the same progression, and completed progress remains valid as the campaign grows.

The long-term game is an ongoing quest. New chapters can add locations, characters, villains, mechanics, obstacles, objectives, level collections, and story decisions. Level identifiers and save data must support growth beyond 50 without renumbering or overwriting existing progress. Chapter and level content belongs in data/resources, not level-specific engine code.

Post-launch content is planned to include additional chapters and level packs, more villains and environments, seasonal events, daily challenges, new obstacles and powerups, localization, and other progression features. Content cadence and exact quantities are production decisions; the architecture must not impose a fixed campaign ceiling.

## 4. Match-3 gameplay

### Board and pieces

Use swipe-to-swap input on adjacent pieces. A normal accepted move must create a valid match unless a configured special rule says otherwise. Resolve all matches, special effects, gravity, refill, and cascades until the board is stable. Board dimensions, spawn pools, move limits, objectives, layout, blockers, and other level rules are data-driven.

The board should support normal matchable pieces as well as mission pieces and special pieces. Mission art such as a key or evidence item should only be matchable when the level configuration allows it. An obstacle can occupy a cell, cover a piece, restrict movement, require hits, count down, or interact with a specific special effect. These behaviors should be explicit in the level and obstacle data.

### Match shapes and powerups

The intended match patterns include straight matches, L/T shapes, and square matches where supported by the rules. Pattern-to-powerup rules should be consistent and taught in play.

- Four in a line creates a Rocket that clears a row or column.
- Five in a line creates a Thunder piece that clears a selected piece type (or follows the configured targeting rule).
- Intersecting T/L matches create a Bomb that clears a 3 by 3 area.
- Special-piece combinations have their own effects, feedback, and animations. Planned combinations include Rocket+Rocket, Rocket+Bomb, Bomb+Bomb, Bomb+Thunder, and Thunder+Thunder.

The exact balance, targeting, and compatibility rules are authored and tuned through configuration. Effects must resolve safely when multiple specials trigger together.

### Obstacles and mission objects

The initial content vocabulary includes chains, locks and keys, tape, bombs, missiles, electric traps, doors, pliers, and pinchers. These are introduced gradually. Each obstacle defines its placement, durability or countdown, what actions affect it, and how it communicates state to the player. New obstacle types should plug into the existing obstacle contract and data pipeline.

Evidence and story objects can include phones, fingerprints, recordings, documents, clues, and keys. Match objectives should make their narrative meaning clear: for example, collecting phone records during the police investigation or using signal evidence in the tracing route.

## 5. Progression, rewards, and retention

The progression design includes levels, stars or another clear completion rating, coins, lives, boosters, treasure rewards, streak or completion bonuses, daily rewards, and a shop. Rewards and costs are configured rather than embedded in gameplay scripts. A reward is granted for an explicitly defined achievement (such as completing a level or earning a rating); ordinary matches count toward score and objectives according to level rules.

Lives limit repeated failed attempts and can be replenished by a configured regeneration timer or by approved reward flows. The final regeneration interval, cap, and refill rules are balancing values, not architecture decisions. Tutorial levels and other explicitly configured cases may have special life-loss rules.

Ads are a planned part of the product, including rewarded ads and, if the final product design supports them, interstitial or banner placements. Rewarded ads may offer a clearly described optional benefit such as an extra life or reward. Ad placements must respect gameplay, platform requirements, and player settings. The game must remain operable when an ad is unavailable or the player declines it. Ad integration is scheduled after the core game loop, progression, and save behavior are stable; it is not a first milestone.

## 6. Story and choices

The first story arc begins with Victor kidnapping Ethan and Amara asking David for help. David chooses to call the police, trace Victorâ€™s signal, or go alone. Each approach receives suitable scenes and dialogue and can affect presentation or selected mission framing. The story proceeds through investigation, leads to Victorâ€™s factory, and continues through confrontations and rescue-related milestones as further chapters are authored. Level 050 is not a story ending. Story scenes recur at campaign milestones, rather than interrupting every few levels without regard to pacing.

Dialogue, portraits, backgrounds, choices, conditions, sound, and transitions should be content-driven. Choice state must be saved and available to story conditions. Branches may diverge and reconverge; the system must support either without hardcoding a single three-track structure. Later chapters can build on prior decisions and introduce new branches.

## 7. Online and live features

Original online-service strategy, now implemented in the project: cloud save synchronization, friend case challenges, weekly score rallies, and daily/event support sit alongside the offline campaign. Keep those network services optional and handle offline, timeout, and account-conflict cases without blocking level play.

These features are not all prerequisites for the initial playable build. They belong on the release roadmap after core gameplay, local persistence, and platform foundations. The plan is to deliver them deliberately, not to omit them from the product vision.

## 8. Platforms and business goals

Godot 4 and GDScript are the current development foundation. VS Code is used for code and project files; Godot is used to import, edit scenes/resources, run, and export the game. Android is a primary release platform. Windows is also a Version 1.0 target. The project should keep input, resolution, performance, and UI layout adaptable so other platforms, including web where appropriate, remain possible.

The intended quality bar is a polished, releasable game with stable performance, legible responsive UI, touch-friendly controls, accessible settings, coherent audio/visual feedback, complete first-chapter progression, working save/reward systems, and no known release-blocking defects. Commercial quality is the goal; it is not a claim that the current project has already reached that state.

## 9. Architecture and content rules

- Keep systems modular, reusable, testable, and maintainable. Give each manager/component one clear responsibility.
- Use the established project folders and contracts documented in the API maps. API maps and `scripts/animation/AnimationFolderResponsibity.md` remain the detailed subsystem references; this plan defines product direction and production order.
- Prefer data/resources for levels, story, objectives, rewards, economy, tile/obstacle definitions, settings, and progression. Adding a level or ordinary content should not require a bespoke engine code path.
- Keep the gameplay HUD responsive and objective-led. A level may override its HUD presentation profile in level data; otherwise the profile follows its objective type. HUD profiles only change presentation and never determine objective rules or progress.
- Keep board resolution separate from story, save, economy, and presentation concerns. Systems communicate through their public APIs/signals.
- Give persistent level and chapter identifiers stable, extensible formats. Migrations must protect player progress as saves evolve.
- Keep a developer tool path for jumping to a level/story scene, inspecting board state, and granting test resources. Developer tools must not leak into release behavior unintentionally.
- New content must be validated for missing data, impossible boards, invalid objective targets, broken story references, and missing assets.

## 10. Production roadmap

Work proceeds in dependency order. A phase is complete when its feature works, is integrated with existing APIs, has appropriate data/configuration support, is reviewed and documented, and has no known critical regressions. Do not start every product feature at once.

### A. Project and engine foundation

Confirm project identity/settings and import pipeline; establish shared constants, signals, JSON/config/resource loading and deterministic/random utilities; document working conventions and developer workflow.

### B. Tile and board foundations

Build tile state/factory/database and board storage/generation/validation. Support configured board sizes and tile pools. Prevent initial matches or repair boards that have no legal move, according to chosen rules.

### C. Match and resolution engine

Implement swipe input, swap validation, match detection, destruction, gravity, spawning/refill, cascade resolution, and stable-board detection. Cover straight and supported special patterns. Add animations through the animation subsystem.

### D. Level playability

Load level definitions, moves/timers, objectives, win/fail states, restart/next-level flow, score and rating. Deliver a simple end-to-end playable level before adding broad content.

### E. Powerups and obstacles

The opening campaign includes a playable starter set: rocket, bomb, and thunder boosters; rocket/bomb/thunder special tiles from 4+, intersecting, and 5+ matches; configured obstacle placement and adjacent-match damage; animated activation/destruction; and thunder audio cues. These are current gameplay requirements, not deferred work. The starter implementation still needs full combination rules, obstacle-specific behaviors (for example timed bomb countdowns and key-only locks), balance, and visual/device review. Introduce core matching and environment mechanics through selected tutorial levels and practice within Chapters 1–5. Unlock boosters after Chapter 5, with guided booster introductions in Chapter 6.

### F. Story and campaign progression

Implement story content loading, dialogue, choices, branch conditions, scene transitions, chapter/map progression, and persistent choice state. Build the initial campaign pack through the factory investigation and a boss-style encounter, with the larger rescue quest continuing beyond this pack.

### G. Product UI, economy, and local save

Deliver boot/menu/map/gameplay/pause/victory/failure/reward/settings/shop screens; coins, lives, boosters, reward rules, daily reward flows, achievements and local save/migration. Polish responsive controls and accessibility settings.

### H. Content and polish

Original first-release milestone: the opening 50 levels across six campaign locations. This is historical scope; the current source campaign contains 1,050 levels and has no fixed final level. This old paragraph is not a live work list. The full campaign continues to receive gameplay review, including the opening levels.

### I. Monetization and online services

Historical roadmap item: integrate ad placements/reward flows, then cloud saves, leaderboards and daily/event services. These systems now have implementation in the project. Keep online services optional so they add rewards, social play and revenue without blocking offline campaign levels.

### J. Release and ongoing chapters

Prepare Android and Windows release candidates, store materials, privacy/consent and service configuration as applicable, support/telemetry decisions, and post-release update process. Continue with new chapters, level packs, seasonal events, and service-backed challenges using the same content pipeline.

## 11. Art and audio direction

The current `assets` collection contains character portraits, a logo/title treatment, puzzle/special/obstacle icons, map and terrain pieces, environment illustrations, and UI frames. Its canonical filenames are being assigned by in-game role. Several files are JPEGs with backgrounds flattened into the image, even where the thumbnail resembles transparency; they may need cleanup or PNG replacement before use as sprites. The assets are a useful starting library, not proof that all production art is complete.

The game uses supplied board, story, launch, map, counter, button, and dialogue art, with transparent cutouts where white/black matte backgrounds prevented layering. Current gameplay uses the available rocket, bomb, thunder, and obstacle artwork. The clean wood-grain art from the new title assets backs the launch logo; the phone mockups are retained as design references. Further art work is for distinct damage/activation states and expressive character animation, not a prerequisite for these playable mechanics.

Audio currently uses the supplied music and UI/match sound effects, plus generated thunder crack and rumble WAV cues. Additional distinct obstacle, cascade, victory/failure, and story cues and saved audio preferences remain polish work.

## 12. Version boundaries

The original Version 1.0 release plan targeted approximately 50 opening levels. That was a launch milestone, not a permanent limit. The current source contains 1,050 levels and has no configured final level; new authored levels extend the campaign in updates. Save The Baby is free to download and play, with ads and optional in-app purchases. Campaign levels are playable offline; cloud saves, friend challenges, weekly rallies, ads and purchases are optional connected features. The current Android APK/AAB export presets use version code 15.

After Version 1.0, continue the campaign and service features as ongoing updates. The game has no hardcoded final level count. The architecture should make continued growth practical while allowing each release to have a clear, achievable content scope.


## Academy progression and story decisions (implemented November 2, 2026)

The player represents David, Amara's lover and guide in the search for baby Ethan. Victor has taken Ethan; bringing him home alive drives the continuing story. The original first 50 levels are the opening campaign, not a separate game or a current limit; the source campaign continues through level 1050.

The opening must look approachable but reward deliberate decisions. Every mission requires evidence collection within a move budget; from level 9 onward it also requires every placed blocker to be cleared. Evidence spawn weights no longer favor the target. Teaching missions offer room to practice; later missions increase evidence amounts, blocker count and durability while tightening the move budget. These values need human playtesting as well as automated checks.

David teaches new mechanics before the player can use them. The content lives in `configs/academy.json` and the level files. The sequence is: matching and goals (1), rocket and tray targeting (4), bomb and early combinations (6), thunder and thunder combinations (8), chains (9), locks (12), devices (16), electric traps (20), character rewards and rescue assists (24), combination practice (28), planning ahead (33), and factory mastery (41). Locked boosters are hidden. Later chapters reuse established skills instead of teaching familiar tools for the first time.

Tutorials use animated banners, short readable pages, Next/Continue and a visible X. Guided actions follow the explanation. Skipping clears every input restriction. Presented lessons are saved in Amara's case file as individual clickable cards with readable detail pages; completed and merely presented lessons are tracked separately so an interrupted lesson can return. Evidence references and saved story decisions have their own cards.

Every chapter offers all three approaches anew. A compact choice button opens a consequence page; Back preserves all alternatives, and confirmation records the decision. The latest approach selects distinct opening dialogue in the next chapter. Decisions alter David's support and investigation scenes, while puzzle objectives, tile pools and move budgets remain independent of route. All choices keep Ethan's safe return as the goal. Existing progress, currency and audio behavior are preserved.

Verification artifacts: `tests/academy_playthrough.tscn` exercises actual pointer input through lessons, skipping, case cards, booster targeting and all six chapter decisions. `tests/academy_balance.tscn` samples goal-seeking play without tray boosters; this diagnostic is not a substitute for human difficulty testing.


### Gameplay guidance, case files and choice cards

Gameplay tutorials use a David speech card, a highlighted target and animated gesture. Use the existing Baloo lettering at 40 logical units on the 720-wide canvas, with up to three measured lines per page, immediate text, Next/Continue and a top X. Measure and render the same font and width. A concise Academy introduction leads to authored board practice; full reference facts remain in the case file. The existing Help Settings shortcut opens the existing settings screen.

Amara's case file is a persistent journal of instructions actually presented and skills actually performed. Each authored lesson page identifies its skill, stable fact ID, exact title and illustration. Only the visible page is recorded. Skipping cannot unlock unread pages; revisiting a rule cannot duplicate it. Performing a swap, creating or firing a special, using a booster, matching a character, or damaging a blocker also records the corresponding skill. Repeated lessons add knowledge to the existing skill card instead of creating another copy.

The case file does not prefill evidence descriptions, future lessons, whole unseen lectures or raw walkthrough logs. Older placeholder sections are excluded. Story decisions remain a separate section containing actual confirmed choices. Each card opens only its own recorded facts, with its explicitly assigned art, Previous/Next controls and X. Keep the level 8 returning-player Continue fix.


### Expressive gameplay feedback

Use an original, coherent action-sound palette: short taps, slides, pops and ascending cascade tones for routine play; separate creation and activation cues for each special; a bright Ethan cue and an ominous Victor cue. Trigger sound with the corresponding movement or impact, with landing audio at arrival. Keep repeated tile effects quieter than special actions, and avoid unrelated combat recordings in puzzle effects. Regenerate the action palette with `tools/generate_action_sfx.py`; audition it in the game rather than judging filenames.

Tray boosters consume inventory but preserve the remaining move count, including any cascades they trigger. Swapping a special piece already on the board still spends one move. Settings provides independent, persistent Move Hints and Tutorials switches, both enabled by default. Coaching panels include a Help Settings shortcut, and the opening map guidance explains these controls. Disabling tutorials safely releases forced input without completing unseen lessons; players can turn either option back on later.

Booster swaps collect both the blast and any ordinary match formed by the swap before gravity runs. Count each objective piece once, including pieces retained as new specials. Five in a straight line creates Thunder when available; announce that reward after the turn resolves so match praise cannot hide it.

From the character lesson at level 24, Ethan is earned through a three-wave cascade and never enters through random spawning. Ethan plus two ordinary pieces of the same type forms an automatic match. Victor also stays out of random spawning: he appears once per attempt after 75% of the move budget is used, if a move remains. Swapping Victor costs one move and replaces all tiles, preserving blockers and granting no collection credit. One tray tap places a stored Ethan gift automatically where it helps most: complete two objective clues, set up a next-move objective match, or favor a nearby clue. Earned Ethan uses the same search. Consuming Ethan in a wildcard match grants five moves once, before failure is checked. Placement itself costs no move and preserves other special pieces.

Objective pieces stay visible while following curved sparkling trails from the board into the actual objective icon, rescue-assist tray, or coin counter. Arrival pulses the destination and shows a grouped gain. Results wait for the final collection flight, with board input locked during that short delivery.

Destroyed obstacles throw textured fragments, expanding rings and larger damage labels. Rockets sweep a bright cross; bombs produce radial bursts; thunder branches across the board. Powerful moves trigger a stronger board shake that always returns to its original position. Praise text escalates in place instead of stacking repeated banners.

Nice, Excellent and Wonderful use compatible processed copies of the supplied recordings. Request only the strongest praise per turn, serialize voice playback, wait until impact effects finish, use a praise cooldown, and prioritize mission announcements. Preserve original recordings and the working music path. Effects must remain noninteractive, bounded and safely cancel when leaving or resetting a level.

### Earned challenges and composed phone cards — November 11 update

Research and accepted corrections are in `docs/design/Experience_Implementation_Decisions.md`, with ten visual references in `docs/references/candy-crush/`. Typography, illustration, rewards and buttons are composed as one card using live text; a permanent map button is not the main introduction to a side activity.

Restoration is now an earned supply challenge after eligible first clears (case 3, then every four numbered cases), at most one opportunity per twelve-hour slot. The next-case transition introduces its actual picture, time and prize; Continue investigation resumes the original action. Case Rewards retains access to an unstarted earned opportunity or active attempt. The map no longer advertises a permanent restoration action, and Daily briefing leads back to the investigation.

Preview and a two-fragment practice swap are untimed. Explicit Start creates the attempt, with its full advertised duration even across reset. New earned attempts reward one Rocket plus the existing coins; reward snapshots and claim markers prevent repeat grants. Existing saved attempts retain their original reward. Tutorials off bypasses the new demonstration. Background time and reference viewing during a started attempt still count.

The mission card emphasizes the goal illustration, larger goal/count/moves and Play. Case story opens the extra narrative. The November 12 completion below supersedes the earlier remaining-work note.

### Five-stage experience completion — November 12

Completed in order: illustrated authored chapter/season introductions with persisted seen state; normal-play daily tasks with Rocket and life claims; visual victory/failure/daily rewards with pinned primary actions and optional summaries; shared typography, reward tiles, button styles, sounds and transitions; graphical phone-layout walkthrough and returning-session regression checks.

Task prizes persist until claimed, including across daily resets; full lives defer an earned life rather than discarding it. Chapter introductions do not bypass locks or repeat on ordinary replay. Back restores the map even when a chapter was entered from Next Case. Result cards resize to keep the main actions available on short screens. No new stored move currency or unlimited-life system was introduced.

Implementation, exact test coverage and remaining physical-device validation limits are recorded in `docs/testing/Experience_Journey_Completion.md`. Phone-layout screenshots are under `.test-data/journey-*.png`.

### Restoration gestures and visible victory settlement

Restoration now supports native touch swipes, mouse drags and two taps, with fragment motion, swap/placement sounds and a completion sting. A completed picture adds 25 points per fragment to persistent total player points, alongside its existing coins, eligible daily stamp and earned Rocket. Later case-score recalculation preserves restoration points.

After a Match 3 win, remaining moves visibly count down at 100 points each. Board boosters then fire their actual effects individually, scoring 250 plus 10 per ordinary tile cleared; other saved boosters wait their turn. The existing first-clear coin bonus stays capped at 25. Only after the count-up and blasts do remaining tiles leave and the result appear. This settlement cannot award twice. Verification and reward accounting are recorded in `docs/testing/Restoration_and_Victory_Feedback.md`.

Replay tool continuity: learned or earned Rocket, Bomb, Thunder and Ethan access follows the player into earlier levels. Early replays preserve inventory and special-match creation; fresh players retain staged introductions. Covered by replay_tools_checks (including save/reload with empty stock). Restoration card swaps emit tile_swap feedback for drag and tap input.

Button loading audit completed: auth, cloud operations, online prices, payments/verification and ad waits now provide visible pending feedback and duplicate protection. Retry/cancellation checks and audit: docs/testing/Button_Loading_Feedback.md. Browser changes are local until backend deployment.

Android v9 release: signed APK and AAB generated and verified with matching content and symbols. Removed required Vulkan filtering by using the mobile Compatibility renderer; actual OpenGL mobile UI checks passed. Production listing verified public in Nigeria; visibility audit and updated listing draft saved under docs. No Play Console upload or Render deployment performed.

Marketing delivery: 20 Godot captures and 8 framed store screenshots, restoration and David instruction/story scenes included; portrait and landscape ~42-second H.264/AAC trailers and YouTube thumbnail/copy created in exports/marketing-v9. Both videos fully decoded and audio verified; PNGs are RGB 1080x1920. Company website project now includes Play Store button and approved title; live deployment awaits Vercel connection. Details: docs/testing/Marketing_Assets_Delivery.md.

Animated ad delivered: portrait and YouTube MP4s, 26.8 seconds, sliding/fading text and scene/audio crossfades; both decode/audio checks passed. Website Play Store button pushed via existing GitHub main branch (c93c798); Vercel deployment success and live button verified. No direct Vercel deploy used. See docs/testing/Animated_Ad_and_Website_Deployment.md.

## 13 November 2026 — Playable promotion and website preview

- Replaced the company homepage's static Save The Baby placeholder with an embedded, real interactive HTML5 preview; added the same preview and the animated gameplay MP4 to the game landing page.
- Built separate website, Google Ads ExitApi and MRAID-adapter variants from `tools/playable/`; Google Ads ZIP is 2,256,764 bytes and contains a single responsive HTML file with inline game artwork.
- Preview includes real match-three swaps, invalid-swap rollback, key collection, cascades, special creation, a free tray rocket, optional sound, replay and a post-play Install action. Clearly disclosed as a promotional preview with no saved progress.
- Rule checks and six Chrome scenarios passed (four viewport sizes, store popup, Google exit, MRAID ready/viewability). Website phone/desktop iframe gameplay and video metadata checks passed locally.
- Canonical website commit `99a6658` pushed through Git; Vercel reports deployment success. No paid ad campaign created or funded, and no ad-network moderation approval claimed.
- Exact upload destinations and video filenames are recorded in `docs/Playable_Ad_and_Video_Uploads.md`; corrected stale upload notes referencing the deleted Documents project and a pending Vercel connection.

Live follow-up: final website commit `cbc0ae8` fixes phone card sizing without relying on the extensionless reference stylesheet. Vercel deployment succeeded. Chrome checks against the public homepage and game page passed at phone and desktop sizes, including embedded gameplay, no horizontal overflow, video metadata and no script errors.
