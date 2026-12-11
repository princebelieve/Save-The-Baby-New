# Business balance review - 10 December 2026

## Product decision

Save The Baby should earn through a clear match-3 loop: visible goals, boards that ask players to plan blocker hits and target collection together, useful recovery choices, and online ad opportunities. The first 20 levels remain onboarding. A free route must remain possible through earned resources, while campaign progress and tray use require internet access. A gate may require an inventory booster, which can be earned, bought with coins, or offered through a rewarded ad when available. Recovery should feel like an opportunity to continue when needed; player-facing copy should explain its immediate benefit without explaining the monetization design.

## What the campaign data showed

- The repository has 1,050 authored levels. Of 1,106 objective entries, 945 (85.4%) are `COLLECT_ITEMS`; 109 are `OPEN_ROUTE` and 52 are `DESTROY_OBSTACLES`. 994 levels have one primary objective and 56 have two. Blockers are separately required on most boards, but collection remains the dominant visible goal. A large target number alone does not create a new puzzle decision.
- Across levels 80-1050, there are 3,751 blockers: 158 have one hit, 2,100 have two, 1,464 have three, 27 have four, and two have five. Of these, 40 require a special hit, 37 require a direct match, and 98 are tray-only gates; these rules can overlap. The old internal note that described blockers as “single-hit” was inaccurate and has been corrected in 871 level files.
- In the current revision 4 actual-Board run, one deterministic evidence-first policy won 68/100 first attempts across levels 51-150 without support. This is a bot sample, not a human win rate.
- A separate 90%-move-budget probe won 76/100 under the same one-policy, fixed-seed method. The higher result is counterintuitive; move cuts alone did not reliably make that sample harder and should not be treated as a difficulty solution.

## Balance revision 4 applied

`tools/rebalance_campaign.py` applies an idempotent difficulty revision to authored levels 21-1050. Levels 1-20 are unchanged. A further campaign update adds a required booster gate every ten levels from level 60 through 1050.

- Collection targets increase by difficulty band: 10% for Easy/Normal, 15% for Medium, and 25% for Hard/Very Hard/Critical Case.
- Ordinary blockers gain one health point. Tray-only, direct-match, and special-only blockers keep their authored health and rules. Revision 4 restores the 59 special-only blockers that had incorrectly received the revision 3 extra hit.
- Move budgets, board geometry, and reward prices are not changed by the difficulty revision. Every tenth-level gate is an added required one-hit tray seal; it is disclosed before play and has an 80-coin first-clear reward.
- Gates rotate the recommended booster and are also present in runtime-generated levels. The gates can be opened with owned/earned inventory, a coin-purchased booster, or a rewarded offer where available. They are an internet progression requirement, not an unavoidable payment or ad requirement.
- The game briefing shows the total blocker hits and special rules; each blocker counter shows remaining health after every hit.
- Runtime-generated levels after 1050 use the same difficulty-scaled collection targets and two-hit ordinary blockers. Cases 1051 and 1100 initialize as stable boards in the Godot checks.
- Generated puzzle chapters are labeled as puzzle chapters; they do not claim to introduce new story episodes. New narrative still needs authored content.

## Coin supply and spending pressure

The 1,050 authored first-clear base rewards total 46,725 coins (before victory bonuses, activities, character rewards, or optional rewarded-ad bonuses). Coin shop prices are 200 for one life, 900 for a five-life refill, 150/250/350 for Rocket/Bomb/Thunder, and 500 for five extra moves. These competing sinks give earned coins a practical retry and recovery role; the lifetime reward total is not a forecast of what a player will hold or spend at any point.

There are 100 scheduled tray-booster gates from level 60 through 1050. Each Critical Case pays 80 base coins on its first clear, below the 150-350 coin price of a tray booster. A rewarded bonus can add another 80 coins on that first clear if available and chosen. The gate therefore consumes inventory or asks for a recovery choice, while the wider coin supply lets players plan purchases across earlier clears and activities. Ad impressions, purchases, and revenue still depend on player choices, network access, consent, and ad fill; these configuration values alone do not demonstrate a profitable economy.

## Current actual-Board diagnostic: levels 51-150

One `evidence_first` policy replayed 100 current level definitions with actual swaps, matches, cascades, refills, objectives, blocker damage, and move limits. It used no booster, coins, extra moves, or retry.

- It won 68/100; 32 attempts failed. The difficulty breakdown was Easy 25/30, Medium 32/40, Hard 11/20, Critical Case 0/10.
- All 10 scheduled gate levels (60, 70, ..., 150) stopped without a tray booster. The other 22 losses were ordinary puzzle failures under this policy.
- On the 90 nongate levels, the policy won 68/90 and lost 22/90. The longest winning streak was 5. In this sample, failures were frequent enough to make lives relevant, but not proof that a human will lose lives at the same rate.
- A failed case consumes one life. The game stores at most five, regenerates one every 30 minutes, and exposes a one-life coin purchase when the player has none. A rewarded or coin +5-move continuation can restore the life spent on that failure if it succeeds. This makes lives a real retry budget, but the level data still needs human playtesting to identify which cases reliably take several attempts without becoming confusing or unwinnable.

This is one deterministic bot policy and one seed per level, not a player win rate. Another strategy, booster use, retries, or human play can produce different outcomes. The harness intentionally tested first attempts without spending coins. A first-attempt loss is not itself evidence that the player needs a booster; follow-up attempts and human choices must be measured.

### Actual-Board diagnostic: levels 50-60

To examine the transition into the more demanding cases, three move-selection policies played levels 50-60 on five refill-seed variants (165 attempts). They won 78/165 on the first attempt. The harness then applied one suggested tray booster where offered and up to two +5 continuations; 159/165 completed. Levels 55 and 58 were the clearest retry-pressure cases in this sample: level 55 won 5/15 first attempts and 12/15 after the simulated recovery sequence; level 58 won 8/15 and 13/15. Level 60's tray-only seal produced 0/15 wins without a tray booster and 15/15 after the suggested Rocket offer.

Six bot attempts remained incomplete after that recovery sequence: three on level 55, two on level 58, and one on level 50. This identifies candidates where a retry and life budget can matter. It does not measure how often people will lose or spend lives: the simulation does not model a player's owned inventory, ad fill, coin balance, or choices between continuing and retrying. A failed level costs one life; a successful continuation restores that life, while a failed continuation leaves the failure cost in place.

### Recovery-path diagnostic

Five representative levels (54, 56, 65, 68 and 71) were checked with three move-selection policies each after revision 4. Six of 15 initial attempts won. The other nine all completed through the simulated recovery sequence: one recommended tray booster when offered, then up to two separate +5-move continuations. Eight of the nine wins used a tray booster; one used a +5 continuation. Level 68, whose clear rule requires a board-made special, returned to 3/3 initial wins after its special-only blocker health was restored.

This diagnostic shows that these particular recovery routes can finish these five cases. It does not prove every level has a winning sequence, and it does not simulate ad availability, real purchases, life regeneration, or human choices. The bot’s fixed policy is not a substitute for playtesting.

### Targeted multi-hit and retry cases

Levels 68, 78, and 88 now ask players to clear three chain seals. Each has two reinforced chains with five visible hits and one chain that requires a special blast; the level description names both rules. Their move budgets are now 23, 23, and 22 respectively. The targets remain three seals, so this adds board work without changing the objective into an unexplained large collection number. The shared recovery picker now offers boosters that can make partial progress on remaining blockers or target tiles, and the failure screen states what a partial booster can hit. A +5 continuation remains available separately.

The final actual-Board harness ran three move-selection policies on each of five board-seed variants using the applied move budgets. It won 30/45 first attempts (10/15 on each level); one suggested booster when available and up to two separate +5 continuations then completed 45/45. Thirteen of the 15 failed attempts completed with the offered Rocket; two needed +5 moves. These are deterministic bot results, not player retry counts, and the harness does not model the player's inventory, ad fill, coin balance, or life meter. It shows that the current recovery sequence can finish these sampled boards; it does not establish a human win or monetization rate.

Levels 55 and 75 provide existing combined-objective challenge examples: 9/30 first attempts won across the same three policies and five board-seed variants, while 26/30 completed after the simulated recovery route. Some seed variants caused all three policies to fail initially on both cases. These challenges create opportunities for the five-life budget and coin life purchase to matter, but the simulation did not spend lives or replay the same player's board. It does not prove that typical players need three to five lives on one case. That target must be confirmed by human playtests and attempt telemetry.

The project files currently define 16-34 starting moves across authored levels (maximum: level 23, 34 moves). The largest single collection target is 59 fingerprints in level 381 with 33 moves. Runtime-generated levels use up to 34 base moves. These maxima alone do not establish difficulty: the board's item spawn rate, cascades, layout, blocker hit rules, and competing objectives determine the real move pressure.

## Candy Crush comparison

King's player-help pages describe multiple level goals (including clearing jelly, collecting orders, dropping ingredients, and clearing routes), five lives, and losing a life when a level is failed. King also documents boosters and extra moves. [Level modes](https://candycrush.zendesk.com/hc/en-us/articles/360000754897-Which-game-modes-will-I-find), [boosters](https://candycrush.zendesk.com/hc/en-us/articles/360000750998-What-are-Boosters), [lives](https://candycrush.zendesk.com/hc/en-us/articles/360000750878-How-do-lives-work).

For scale, a community-maintained Candy Crush reference reports a 45-move level (level 9441) and a historical 90-move beta version of level 15. Community references say level 1000 once required 1,000 candies of each of three colors (3,000 orders total), later reduced to 500 each (1,500), before the level was redesigned; its current listed design is 100 blue candies, 100 frosting layers, and 70 bubblegum layers in 25 moves. These are community-maintained and version-dependent examples, not an official King all-time specification. [Candy Crush move history](https://candycrush.fandom.com/wiki/Moves), [level 1000 history](https://candycrush.fandom.com/wiki/Level_1000), [Candy Order levels](https://candycrush.fandom.com/wiki/Candy_Order_levels).

Against those examples, Save The Baby's 34-move maximum is below Candy Crush's cited 45-move example and its historical 90-move beta outlier. Save The Baby's largest single collection target (59) is also far below the 3,000-order historical level-1000 reference. These raw counts are not a fair one-to-one difficulty score: Candy Crush counts several candy colors and layered blockers, while Save The Baby has its own tile spawn rates, cascades, blocker health, special-only rules, and route objectives. The contrast reinforces that much of Save The Baby's ordinary collection workload is modest. Strong challenges should combine substantial collection, blocker routing and hits, board shape, and constrained moves; the Candy Crush figures serve as context for scale.

The practical lesson for Save The Baby is to make the player solve distinct board problems and make recovery choices understandable. Our campaign's 85.4% collection-objective share is a larger weakness than a lack of more move cuts. King says offline players cannot sync their profile or join online events/challenges; that support page does not establish that Candy Crush requires internet to start each level. [King account and offline features](https://candycrush.zendesk.com/hc/en-us/articles/360004457758-Why-should-I-log-in-to-my-profile).

## Online access and revenue

The current release code checks for a connection before a campaign level starts and again before using a tray booster. A required tray-only seal now appears every ten levels from 60 onward, making inventory use a recurring progression choice. This is a monetization design hypothesis, not proof of ad exposure: online access does not guarantee an ad request will fill, be shown, or earn revenue. The game still needs a production Android check of consent/age treatment, ad fill, and actual UK impressions. Editor simulation bypasses the online check, so these Godot runs do not test live ad delivery.

## Still required before calling this a business-ready campaign

1. Playtest revised cases with new and experienced players. Track first-clear rate, attempts per clear, five-life depletion, elapsed time between failures, and whether boosters, coins, rewarded ads, or +5 moves help complete the case. Identify a deliberate subset expected to take roughly 3-5 attempts for a substantial share of players, while checking that repeated attempts reveal a solvable route and don't obscure the goal. A useful failure can lead to a win on a retry or with a recovery choice; first-attempt wins alone are not the success target.
2. Check representative Easy, Medium, Hard, and Critical cases across several seeds. A deterministic bot is a diagnostic tool, not a human substitute.
3. Audit whether each recovery offer is useful on the actual board. A tray gate offer may open the gate without completing the case; the UI must say that plainly.
4. Compare earned-coin income with life, booster, and +5-move costs before changing prices or reward quantities. Include coins spent per successful clear and how often players return after their lives run out.
5. On real Android release builds, verify level-start access, purchases, rewarded completion callbacks, and UK ad fill. Connectivity alone cannot promise an ad impression.
6. Continue authoring story episodes beyond level 1050. The new runtime generator extends puzzles, but it does not generate new narrative scenes.

`BalanceMetrics` records per-attempt outcomes and lives in a local diagnostics file and does not upload them. This is useful for development, but it does not provide campaign-wide pass rates or life-depletion data from production players. Profitability and product tuning still require Play Console and ad-network reports for installs, retention, impressions, fill, and revenue, plus privacy-compliant gameplay measurements if per-level retry and life use are needed.

This is a measured gameplay and progression change, not a revenue forecast.
