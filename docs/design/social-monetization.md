# Friends, challenges, and the weekly rally

## Friends

- Online features require a signed-in Google game account with its cloud progress loaded.
- Each account receives an opaque 8-character friend code. Players exchange codes themselves; requests require the other player to accept.
- The game has no chat, public player names, or real-money transfers.
- A player may ask each friend for one life per UTC day. A friend can send one life for that request. The gift stays in the inbox until the recipient's cloud save has room below the 5-life cap.
- Claiming a gift updates the server save and revision in one database transaction. Repeating a claim returns the saved profile and does not add a second life.

## Friend case challenges

- The inviter challenges the next unlocked campaign case. The recipient must have that same case unlocked before joining.
- Challenges can use any positive, safely represented level number that is unlocked in the player's cloud save, including deterministic puzzle cases generated after authored level 1050. The backend must not treat 1050 as the end of the campaign.
- Invite links expire after 14 days and can be joined by one opponent. The link page offers an Android app link and shows the code for manual entry if the app does not open.
- Android's native share sheet sends the link. Incoming `savethebaby://challenge/<code>` links are stored on-device until the account is ready; a failed network join remains available to retry.
- Both players can submit one result. A win scores `100 × stars + moves remaining`; a loss scores zero. There is no purchase, cash prize, or wagering in a friend challenge.
- Results are accepted only before the 14-day invite expires.
- Challenge results currently come from the game client. They are recorded once and bounded, but the service does not replay and verify every board move. Treat them as friendly comparisons, not a cheat-proof ranked mode.

## Weekly Rescue Rally

- The event runs Monday 00:00 through the following Monday 00:00 UTC.
- Players can enter up to three distinct campaign cases per UTC day and 21 per event. A case must have been cleared during that event and saved to the signed-in cloud profile; it can count once. Replaying an entered case can improve its score without using another daily entry.
- The score for a case is the best saved star result submitted during the event. Total stars determine standings. Equal scores are ordered by the time the player first reached that total, then friend code.
- The top three receive 500, 250, and 100 virtual coins after the event closes. The server calculates rank and awards once per player and event. A prize remains claimable for 90 days. Those coins can buy the existing campaign tools and lives; they have no cash value and cannot be transferred.
- The scoreboard shows friend codes instead of Google profile names. Missed submissions are saved locally while offline and retried after the cloud save syncs. Daily entry limits and prize claims are enforced by the server.
- Rally eligibility checks the timestamps and stars in the authenticated cloud save. Because the Godot board simulation is not run on the service, a modified client can falsify a save; the event uses small virtual prizes and should not be marketed as audited competition until replay validation exists.
- Rally entries include completed generated cases beyond level 1050 when their result and completion time have been saved to the cloud profile during the event.

## Purchases, ads, and the campaign

- Google Play remains the only payment processor for coin packs. The game does not collect or store card or bank details.
- Coins from the rally, earned campaign coins, and purchased coins stay separate in the cloud wallet and campaign save, and server-side supply purchases debit the correct balances once.
- Campaign levels and tray boosters require an internet connection. Ads, cloud saves, friend challenges, life sharing, rallies, and real-money purchases also use network services. A rewarded ad is offered when the game identifies a useful recovery; it is optional and ad fill is not guaranteed.
- A loss may be deliberate by a designer, but any TRAY ONLY gate must be disclosed before play and have a verified route through an owned tool, a rewarded offer, or a coin purchase. Do not promise that every hard level requires payment or an ad.

## Release checks still needed

- Test the Android share sheet, browser landing page, app link, same-case opening, offline retry, and app upgrade on physical devices.
- Verify life inbox behavior at zero lives, four lives, and five lives with two devices and interrupted requests.
- Verify rally UTC rollover, three-entry caps under concurrent requests, tie ordering, previous-week claims, and interruption recovery against the live MongoDB service.
- Add deterministic board replay validation before increasing competition prizes or describing standings as cheat-proof.
