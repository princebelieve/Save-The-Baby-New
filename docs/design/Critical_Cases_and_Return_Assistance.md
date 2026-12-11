# Critical Cases and return assistance

Originally implemented on 5 November 2026 and expanded on 10 December 2026. The game uses **Critical Case** as its player-facing label.

## Authored challenge cases

Levels 60, 70, 80 and every 10 levels through 1050 are Critical Cases: 100 physical JSON definitions in the existing levels folder. Each has a required tray-only seal, one hit to open, alongside its evidence goal. This regular gate cadence is a deliberate monetization and online-engagement choice; its player fairness still needs human testing.

The seal survives ordinary matches, board-created special blasts and Ethan assists. A Rocket, Bomb or Thunder fired from the inventory can break it. Cascades triggered by ordinary play do not change this rule. A booster can be earned, received as a scout gift, awarded for a completed ad, or bought; its source does not change its effectiveness. Boosters still require aiming, and using one does not guarantee that the remaining evidence objective will be completed.

The briefing says **CRITICAL CASE**, recommends a supply, and discloses the **TRAY ONLY** rule before play. The obstacle shows a **TRAY** badge, and a resisted hit explains the action. A player can clear it with an owned or earned tray booster, a one-time scout supply when available, an optional rewarded ad, or a coin purchase. Starting the level and using a tray booster require an internet connection. Ads and real-money coin purchases also need a connection, and ad inventory may have no fill. The rewarded offer gives the specific tool needed for the gate; it remains opt-in. The shop shows the booster price and keeps coin purchases behind its confirmation screen. A booster opens the seal but does not guarantee the rest of the level is won.

Recommendations rotate across Rocket, Bomb and Thunder. Cases 100, 300, 500, 700 and 900 offer one matching scout supply before play. Each gift is saved with its claim marker in the same progress transaction; revisiting or restarting cannot claim it again. Every level requires internet access to start, and tray boosters require internet access to use. Critical first clears award 80 base coins. The other first-clear tiers remain Easy 30, Medium 40 and Hard 60. Runtime-generated cases use the same ten-level gate cadence after the authored campaign.

## Return assistance

The settings live in `configs/difficulty_policy.json`. The current rule requires:

- An added Medium, Hard or Critical Case with at least three failed attempts.
- At least six hours since the saved last activity, followed by a return session.
- A 30-minute window to choose the assisted attempt.
- No previous assisted attempt for that case and no other return assistance within 24 hours.

An eligible attempt gets four extra moves, a refreshed opening seed and 1.6 times the mission tile's authored spawn weight. Its refill generator has a 20% chance to allow an ordinary weighted spawn instead of rejecting an immediately matching refill, allowing more favorable cascades. The initial board still starts stable and must contain a legal move.

The preview is deterministic within the saved return window, so reopening a briefing does not repeatedly reroll it. The bonus is consumed when Play starts, not when the briefing opens. Failure history and claims persist in the player's progress and travel with that profile's cloud save. Clock rollback cannot claim a window. Returning never removes a Critical Case seal's inventory-booster rule.

The authored level files remain the base definitions. Runtime assistance makes an attempt-only copy; it does not rewrite the levels folder or silently replace the whole campaign. Spending history is not an input. A failed continuation is counted as part of the same attempt rather than a fresh failure toward the three-attempt threshold.

## Evidence and limits

King's support describes boosters as assistance for difficult levels. Community players report that returning can feel easier, but those reports do not verify King's exact spawn algorithm, absence timer or a rule that its levels necessarily require boosters. This project's return policy is our implementation, not a claimed reproduction of a confirmed King algorithm.

- Official booster explanation: https://candycrush.zendesk.com/hc/en-us/articles/360000750998-What-are-Boosters
- Player observations, not developer confirmation: https://community.king.com/en/candy-crush-saga/discussion/comment/3460766

## Validation

- `difficulty_checks`: 775 passing checks in the current source. Coverage includes all 100 scheduled Critical Case definitions, one-hit gates and disclosures; board badge; repeated ordinary damage; board-special blasts; Ethan exclusion; all three inventory booster kinds; real inventory consumption; one-time scout supplies; saved return eligibility; a refreshed seed; increased target weights; rollback protection; one-time assistance consumption; and the three authored five-hit challenge cases.
- All 1,000 added level definitions and opening boards pass the progression suite after these changes.
- On the current level 1050 definition, the three-policy sampler has no win without a tray booster. With one suggested Rocket and up to two separate +5 continuations, one policy wins and two still fail. Those two are remaining bot attempts, not evidence that a player has no legal solution. This is a deterministic diagnostic and does not model whether inventory, ad fill, or coins are available.
- Three actual assisted playthroughs on case 105 win three of three, compared with one of three in its ordinary economy-revision definition using the same three policies. Assisted case 105 has 30 moves versus 26 ordinarily. These are bot-policy observations, not human probability estimates.
- A rendered 450-by-800 briefing check verifies the Critical Case presentation and recommendation flow.

Raw results: `.test-data/difficulty-checks.json`, `.test-data/critical-case-trials.json`, `.test-data/return-assistance-trials.json`. The earlier 57-playthrough economy report predates the inventory seals; its free-win observations must not be interpreted as a promise that current Critical Cases are winnable without tray boosters.

The signed version 6 client was the artifact for these additions at the time of this 5 November 2026 validation. Current Android APK/AAB export presets use version code 16. This historical validation note does not establish which version is currently live on Google Play. Combined spending still requires the updated backend, and live Google Play payments and actual AdMob inventory require device/Play-track validation.
