# Save The Baby release checklist

Build on the current working changes. Use the November 21 release commit as a comparison point. Review and test related changes together before committing them.

## Campaign and presentation

- [ ] Audit the current campaign changes and identify which solve problems visible in play.
- [ ] Playtest the factory chapter, levels 41–50, as the first complete chapter.
- [x] Make level 50 play the access-log clarification scene and chapter payoff in sequence.
- [x] Apply each level's authored backdrop during play and shift the factory chapter from exterior to workshop settings.
- [ ] Mix very short boards, generous cascade levels, low-move puzzles, and longer boards that open in stages.
- [ ] Vary layouts, goals, visual themes, obstacle responses, and win animations. Check that boards are recognizable without their numbers.
- [x] Prototype a disclosed tray-only trap at level 49 and surface the matching ad and shop offers when it remains.
- [x] Add one one-hit, disclosed TRAY ONLY gate to each of the 20 Critical Cases, with a named booster recovery path.
- [ ] Tune the tool-centered puzzles after player testing confirms the rule is readable and attainable.
- [ ] Playtest the first tray-booster gate at level 49 with no booster inventory, a rewarded ad, and a coin purchase.
- [ ] Playtest all 20 disclosed Critical Case tray seals with an empty tray, owned tools, scout gifts, rewarded-ad no-fill, and coin purchases; tune their cadence and move budgets from results.
- [ ] Give chapter finales full story scenes with a payoff and a reason to play the next chapter.
- [ ] Apply the tested pacing across the campaign and check the later levels for repeated layouts and goals.

## Rewards and purchases

- [x] Add a rewarded tool offer when the board's recovery check finds a tool that can finish the objective and the player has none.
- [x] Add retry controls and clear status text when Google Play pack prices or online coin prices are missing.
- [ ] Playtest the tool offer on Android and tune when to display extra moves.
- [x] Show the specific tool or move price at the point of need, with direct access to the existing supply shop.
- [ ] Verify the named booster, rewarded offer, and coin price match the remaining TRAY ONLY seal at each Critical Case on Android.
- [ ] Verify earned coins, purchased coins, tray inventory, lives, and ad rewards through retries, restarts, and interrupted sessions.
- [ ] Verify Play Billing on an Android test track, including cancellation, pending purchases, duplicate receipts, and fulfillment.
- [ ] Verify rewarded ads on Android with test ads. Check no-fill behavior and track requests, impressions, grants, and recovery outcomes.
- [ ] Review interstitial placement around natural breaks and opt-in ad offers.

## Reasons to connect and share

- [ ] Let players share a link to challenge a friend on a recognizable board. Verify the invite opens the right challenge.
- [ ] Add friend life requests and gifts with server-side limits and duplicate-claim protection.
- [ ] Add online competitions with rules, standings, and gold or coin prizes that buy campaign help. Verify scoring and prize claims on the server.
- [ ] Verify the offline and reconnect experience for saved tools, offers, invites, gifts, and events.

## Release verification

- [x] Run all 24 Godot suites with failure detection; validate campaign/story progression, difficulty, purchases, ads, UI, and API behavior.
- [x] Run the server test suite (24/24) and source JSON validation.
- [x] Verify GitHub `main` and the live Render `/health` endpoint (`200`, `{"ok":true}`) through the approved network path.
- [ ] Verify the authenticated `/v1/catalog` with a Play tester account; it cannot be checked without a signed-in game account.
- [ ] Restore Render account diagnostics through a supported MCP client; the current ChatGPT callback is rejected as unregistered before Render account authorization.
- [ ] Play the chapter on Android with and without a connection; verify ads, purchases, and one online-gated loss recovery.
- [ ] Verify that existing player progress, inventory, and purchases survive an upgrade.
- [x] Review the exact files, verify `main`, and push the tested development checkpoint (`62d43b4`).
