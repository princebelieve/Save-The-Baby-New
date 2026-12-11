# Save the Baby gameplay structure

## What changes in the running game

The campaign already has briefings, board counters, difficulty labels and story scenes. The changes below concern what the board counts, what its objects do, and when the game records a story outcome.

Levels 1–50 are the opening of the same 1,050-level source campaign, not a separate game or a frozen tutorial pack. Review difficulty, clarity and mechanics across the whole progression; improve opening levels when they need it and preserve their role as the first lessons for new players.

The counts in this historical inventory predate balance revision 3 and the recurring gate rollout. It recorded 1,050 levels, including 945 with a collection objective, 52 with obstacle destruction and 53 with opening a route. The old totals of 4,054 obstacles and 20 Critical Cases are no longer current. Current levels 60, 70, 80 and every 10 levels through 1050 have a disclosed required TRAY ONLY seal. Counts describe level data, not measured difficulty; actual difficulty depends on how quickly play and cascades complete objectives and blockers.

| Live behavior | Required change | What proves it works |
| --- | --- | --- |
| Level 48 reads the first objective, 30 clocks, and also requires all eight authored blockers to be cleared. | Author required board objectives explicitly. Allow obstacles to shape a route without becoming separate requirements. Preserve the existing win conditions of levels that have yet to be migrated. | A migrated board wins when all its declared conditions are met, even if a non-required blocker survives. A second declared condition independently prevents a win until met. |
| The last level in a chapter can display “Lead verified” before its follow-up scene. | Author the mission outcome and the event that confirms it. Record completion when the outcome is confirmed, with progress preserved across a restart. | The closing board can be won before its follow-up scene. Returning later still brings the player to the outcome, and confirming it completes the mission once. |
| The shared obstacle damage path gives the same one hit to eligible obstacles on or beside a resolved tile. | Give obstacle types distinct gameplay rules and visible states. Use level layouts that make those rules affect decisions. | On the pilot board, an adjacent match can clear tape while a key-operated lock survives that same hit and opens when its key is collected. Board layout gives the lock a clear purpose. |
| Victor's arrival has a warning. Swapping him can still refresh a poor board. | Replace that refresh with a visible harmful action that fits Victor and gives the player time to react. | Ignoring the threat makes the current objective harder. Preparing the indicated response limits the damage. |

## How the campaign should become more varied

Work from the campaign's existing story beats and choose board actions that make each beat playable. Collection can verify a lead. Opening a route can make a location accessible. Moving a piece to an exit can complete a delivery. Clearing specific targets can interrupt a threat. Protecting a piece or responding to an announced hazard can make timing matter. These are examples of decisions to design around. Use the story, layout, and stage of the campaign to decide which actions fit each case.

Build a playable sequence that includes a teaching board, a board that asks the player to apply what they learned, and a harder board that combines it with a familiar rule. Change the shape of the playable area, the route to the objective, the obstacle rule, or the order of tasks wherever those changes demand a different decision. Set moves after playing the boards. Compare first-available swaps with objective-directed play on the same seeds, using moves remaining and objective progress on losses. A hard board that consistently ends early under either approach needs a different challenge. A hard board that consistently defeats both approaches needs a clearer or more achievable route.

## Online assistance during play

- Starting a campaign level and using a tray booster require an active internet connection. The game checks connectivity before each action; a failed check does not spend a life or consume a booster.
- Rewarded ads, real-money purchases, cloud synchronization, and Friends & Events use online services. Keep those services optional and do not make them the only way to enter or play a campaign level.
- A designated tray-only seal cannot be cleared by a board-created special. Label the seal TRAY and explain that it needs an owned tray booster. The player needs an internet connection to use a tray booster; ad inventory and online purchase services can still be unavailable even when connected.
- Case journal entries bundled with the campaign are stored locally. Live events and cloud-backed information need an internet connection and should identify that requirement without interrupting the current board.
- At a close loss, show help suited to what remains. Extra moves are one option. A post-win interstitial is separate from assistance.

## What a level and a mission promise

Winning is earned by following the board's rules and completing its objectives. Introductory levels can guide the player to an easy win. In most later cases, concentration helps the player see the problem, and victory takes active work to solve it. Give players reasons to retry with a different plan, create and time specials, spend an earned booster, consult the online Case File, or choose a rewarded ad or coin-funded offer when it addresses a specific obstacle to progress. A story payoff gives the player a reason to want the win.

Choose support by what it lets the player accomplish. For example, a blast can open the remaining route, while extra moves can give a player time to set up the direct match still required. A purchase or ad should make a useful action available. The board still determines whether the resulting play satisfies the objective.

A **mission** is an investigation task with a named outcome in the story. It answers who is trying to do what, why it matters now, and what event will finish it. A mission can take one level or several. The existing story guide determines its length and outcome. A chapter can contain several missions.

A **level objective** is a measurable board action with a specific purpose in the mission. Every required objective must be visible before the first move and trackable during play. Set the count and tell the player what completing it will accomplish. For example, “Collect 4 keys to open the records room.” A level can have several required objectives and optional rewards.

The current runtime reads the first entry in the level's `objectives` array and checks board counters in `_mission_objectives_complete()`. That function checks a level win condition. Use an **objective sequence** to group boards that work toward one shared gameplay outcome. The first board introduces the action simply, later boards add decisions, and the final board achieves the shared outcome. Each board still has an explicit level objective and a result of its own. A mission is the story task those objectives serve and can contain more than one objective sequence.

Implement and playtest one complete objective sequence at a time. Use the existing story guide to write every conversation around the adjacent objectives. Show what happened while the player pursued the previous objective, what that changed, and why the precise action on the next board is necessary. The continuing search should carry consequences forward in the way the user described with Atlantis.

| Moment | What the game must show |
| --- | --- |
| Mission begins | The immediate problem, the intended outcome, and why it matters to the search for Ethan. |
| Level begins | What to collect, clear, protect, or deliver, where it matters, and the moves available. |
| An objective is achieved | Update the counter after the board resolves and name the completed action, such as “Records room unlocked.” If anything else is required, show what remains. |
| Level is won | All required objectives are satisfied. Show what the player accomplished and how it moves the mission forward. Resolve the final allowed move before deciding the result. |
| Mission is completed | The promised story event happens on screen or is confirmed in the result scene. Reveal what changed and why the next lead matters. |
| Level is lost | Name the unfinished task and how close the player came, such as “Records room still locked. 3 of 4 keys collected.” |

When David nearly reaches Ethan, show who intervened, what they did, and what David learned or secured anyway. Ethan's eventual return remains the awaited payoff. Each mission has its own promise and can deliver it while the search continues.

## What the player reads from the board

| Object | What its appearance should tell the player |
| --- | --- |
| Ordinary tile | Which tiles it matches. When it is a case target, its icon and counter show what collecting it contributes. |
| Objective object | What has to happen to it. A collectible, a portrait to clear, and a piece that must reach an exit each need distinct cues. |
| Obstacle | What it blocks, what acts on it, and how much damage or work remains. A reinforced version needs a visible state change. |
| Created special | What area or tile type it affects and how the player triggers it. |
| Booster | A tool the player chooses to use. The tray shows its effect, usable targets, and quantity. |
| Character | Whether the character helps, threatens, or serves as a case target. Show what happens if the player acts or waits. |

For every obstacle, define which actions damage or bypass it, whether it affects swaps, matches or falling pieces, and what changes when it clears. Health counts eligible hits. A key-operated lock or a countdown hazard must show its own condition. Use separate visual cues for a hazard and a similarly named booster. Each booster keeps a predictable effect across levels, with any interactions taught on the board.

Before a level begins, summarize the number of blockers and their combined hit count. Explain every special rule in the briefing. Keep each blocker’s remaining-hit number visible and readable while playing, and update it after each hit.

Victor takes credit and makes things worse. His appearance should telegraph a specific threat and give players a readable chance to respond. If the detective crosses and destroys an obstacle, preview the target and landing square before the player commits. Show Ethan's wildcard rule when the player can use it. When a case uses a character portrait as a target, the objective explains what clearing it achieves in the story.

## What progression means from the first level to the last

Use the campaign's full length when evaluating progression. Compare comparable cases near levels 100, 250, 500, 750, 1000 and 1050 while developing each objective sequence. A later hard case should require more foresight than an early hard case, even when their move budgets are similar. Increase the need to sequence actions, manage access to objectives and respond to visible threats. Use easier cases for teaching and pacing throughout the campaign.

Record the move budget, moves used, remaining objectives and what caused fast wins. Compare several starting boards under the same play policies, and review any fast win on a demanding board. Intentional fast wins include a teaching board or a player setting up a powerful combination. A fast win from a routine cascade that bypasses the intended board decision is a reason to revisit that layout. Assign move budgets after testing the decisions, then retain late-campaign comparison cases as the opening sequences change.

| Campaign stage | Board appearance and behavior | Difficulty and obstacle progression |
| --- | --- | --- |
| Opening | Open boards with a visible target and room to learn. | Introduce one rule at a time. Give enough moves to try it and see the consequence. |
| Early missions | Add pockets, gates and exits where they serve the case. | Ask players to choose which route or target to work on first. Introduce visible reinforcement where it changes that choice. |
| Established investigation | Use split spaces, constrained routes and layouts with distinct objective areas. | Combine familiar rules so clearing one obstacle can enable another action. Make careless moves cost time or access. |
| Late cases | Use layouts that fit the location and the task, with clear routes and threats. | Demand sequencing, planned combinations and tradeoffs. Keep room for easier cases between demanding ones. |
| Final available case | Build the board around the last mission's specific task and show its outcome. | Test mastery of familiar rules and deliver the mission's promised result. |

These stages describe what the campaign teaches and expects. Assign them to the actual missions in the story guide. A higher difficulty rating should reflect the decisions demanded by the layout, obstacle order, available tools and move budget together. Use extra obstacle health where it makes a route or move choice matter.

## What every level needs before it ships

Record the mission, its promised event, this board's measurable objectives, what the player sees before and after play, and the rule behind every new object or interaction. State which decisions make the board easy or hard. Use the existing story guide to fill in the case details.

Test the same starting board with ordinary swaps, deliberate play, and a deliberate attempt that uses an appropriate tool. On a hard case, record which rule or decision caused the loss, whether a different plan improves progress, and whether the proposed support changes the outcome. On a win, record the moves left and the board actions that earned it. If ordinary swaps or straightforward goal matching repeatedly clear a hard case, revisit the board's demands.
