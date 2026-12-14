# Bidwatch

Run concurrent loot auctions on Hailstone. Each character can choose an Auction desk, Multi-lot board or Raid mini while the same bids, clocks and officer records stay active.

Version 0.3.0 is an unsigned local development build. It has offline tests against Lua 5.4 and 5.5. A live raid and server allowlist check are still needed. The script uses Hailstone's Lua and ImGui APIs. It does not modify the client, server, inventory or an external DKP database.

## Try it

1. Extract the **contents** of `Bidwatch-0.3.0.zip` into a new `scripts/lua/Bidwatch/` directory under Hailstone's own data folder. Verify that `scripts/lua/Bidwatch/init.lua` exists. For a source checkout, the contents of `addon/` go in the same directory.
2. Once in world, run `/lua run Bidwatch`. The host must permit scripts and the read, commands, events, chat and UI capabilities. Use `/bidwatch` to show or hide the panel. Enable autorun in Scripts if desired.
3. On a new character, follow the three-step practice auction or choose **Skip tour**. Open the sample Crown of Starlight, close bidding, then verify Kestrel's MT declaration or exclude it. Confirm the sample award to see who wins. The example has its own bids, clock and ledger. It sends no messages and records no real awards. Finish or skip once per character. Replay it from **My view** or with `/bidwatch tour`. Any real lots keep running during practice.
4. To auction a real item, choose **New lot**, type the item name and select **Open bidding**. For a linked drop, choose **Unrolled → Bid setup**. New characters start with open raid bidding, a 20 DKP minimum, a 5 DKP minimum raise and 60 seconds on a fixed clock. The highest eligible offer pays its bid, including a sole bidder. The simple form lets you change the channel, minimum, raise and duration for this item. Its announcement destination follows the bid channel.
5. Call for bids manually unless you enabled automatic chat. For lot 1, a player could type `/rsay !bid 1 35`, raise with `/rsay !bid 1 50 MT` or withdraw with `/rsay !pass 1`. At close, check declarations and points with your guild, then confirm **Award**. The result appears in **Ledger**.

**Advanced options** opens the full setup. Changing to an incompatible method or multiple sources makes **Reset to simple rules** replace that lot's draft with the open raid preset. A simple draft keeps your edits when you expand and collapse it. **More** contains review, intake, the ledger, rules, officers, personal settings and the tour. Narrow windows use a page picker. Turn off **Simple interface** in **My view** for the full navigation and setup.

Existing characters retain their settings and skip the automatic tour. To adopt the preset, choose **Rules → Bidding → Load simple defaults → Save rules**, then enable **My view → Simple interface**. A saved custom rule set that needs advanced options still opens in full. Active and queued lots retain their own rules.

The opening and result calls are off initially. Use **Rules → Timers** to allow sending from this character. Bid, pass, officer proposal and report-sharing buttons can send chat independently of that setting. The game can refuse or delay chat. Check that messages arrived.

## Personal layouts

| Command | What it opens |
| --- | --- |
| `/bidwatch tour` | Start or replay the practice auction |
| `/bidwatch desk` | Item queue and detailed standings, history, frozen rules, clock and review |
| `/bidwatch board` | One to four columns of concurrent auctions. Inspect a lot to open its desk |
| `/bidwatch mini` | One small window with a lot picker and compact controls |
| `/bidwatch settings` | Startup layout, automatic switching, accents, spacing, alerts, quick bids and confirmations |
| `/bidwatch new Item name` | New lot form with a name filled in |
| `/bidwatch bid 6` | Bid form for lot 6 |
| `/bidwatch rules`, `unrolled`, `review`, `officers`, `intake`, `ledger`, `live` | Open the named page |
| `/bidwatch save`, `/bidwatch hide` | Save now or hide the window without stopping the clocks |

For automatic switching, set Mini at or below 1 and Board at or above 3 with Auction desk as the base view. The board threshold wins if the thresholds overlap. Choosing a view manually disables both thresholds. Each view has its own window size and position. Presets under **My view** apply only to this character.

## How players bid

Players can send plain messages without installing Bidwatch. Always use the lot number. For a two-officer private auction, send the same bid, revision or pass to both officers.

```text
/tell Rell !bid 6 125 MT for Kestrel
/tell Nara !bid 6 125 MT for Kestrel

/tell Rell !bid 6 65 Alt for Tavi
/tell Nara !bid 6 65 Alt for Tavi

/tell Rell !pass 6
/tell Nara !pass 6
```

These are separate examples. Higher-only revisions will reject a lower offer. An ordinary public bid might be `/rsay !bid 7 90 Main`. Omit the recipient when bidding for the sending character. The parser accepts the tag before or after the amount. It checks the message format. Officers check the declaration and recipient. A rejected edit leaves the previous valid offer in place.

The **Bid** page can fill in a recognized opening announcement. Verify the sender, channel, lot and officers before sending. Incoming suggestions expire after the initial duration. Enter a lot manually during an extension. **Withdraw #** sends a pass to the original destination of that numbered offer. Each lot has its own shortcut for the current session. With two officers, verify both receipts. A queued message still needs confirmation from its recipient.

## External DKP and officer review

Use your guild's usual DKP site to check points and eligibility. Add its public HTTPS address under **My view** if you want it visible in the bid and review forms. That address stays local. Bidwatch never contacts the site, links characters, imports balances, reserves points, deducts points or updates a guild database. The ledger records the agreed price for the officer who posts results.

Each sending character gets an independent bid on each lot. A revision changes that sender's offer. Pass removes it. Any character can claim Main, MT (Main Trio) or Alt. At close, officers must check each MT or Alt declaration and each bid for another recipient, including losing offers. Open **Review** to find pending lots. Verify the sender and recipient, or exclude the offer. The winner and payable price are recalculated after an exclusion. **Exclude an ineligible bid** on the lot also covers incorrect ordinary Main offers. Review again after reopening.

No local record can decide whether two characters belong to the same person or whether someone has sufficient DKP across simultaneous auctions. Officers check those cases externally. The default Alt policy is unrestricted. Optional caps, ranking penalties and main-first rules apply to declared bids.

## Collect loot from officer chat

1. Join a dedicated chat channel. Open **Officers**, enter its exact name and your current local channel number, check **Use for officer communication** and save the mapping. Link collection is enabled by default once a channel is mapped. You can restrict it to the two named officers.
2. Post one or more real game item links there. Each supported link goes to **Unrolled**, including multiple copies of the same item. Plain-text names, tells and other channels are ignored. **Skip duplicate unrolled item IDs** is optional. Use it only when reposts should be treated as duplicates.
3. **Bid setup** fills the item and lets you choose the method, channels, minimum and clock. **Queue** saves the item with the current rules. **Release** sets one copy aside locally and sends nothing. **Restore** makes that copy available again. Releasing an item is separate from a bidder's `!pass`.
4. Removing a queued copy or cancelling its auction returns it to Unrolled. Confirmed awards are linked to the ledger. Capturing an item never starts a timer or announces it to the raid. Inbox entries stay local to that character and are limited to 500 per night. A new night clears the inbox and queue, so finish outstanding items first.

## Simultaneous channels

Every open item has its own lot number, set of accepted channels, announcement channel and clock. For example, open lot 6 using private tells and raid calls, then lot 7 using Open DKP in raid chat, then lot 8 using Open DKP in a named RaidBids channel with guild calls. In **New lot → Advanced options** uncheck any intake sources you do not want for that item. A mapped named channel can have a different number on each client. Verify its current slot after reconnecting.

A bid or pass must include the lot number and arrive on one of its accepted channels. The same sender can bid on all three lots. `!pass 7` in raid chat withdraws only lot 7. The channel filter changes the visible list while every lot continues to run. Keep lot numbers unique across simultaneous auctions.

**Ledger → Start next night** requires every open or review lot to be settled first. It keeps past awards and saved settings. Win counts apply to the sending character for the current night.

## Auction rules

**Save rules** applies to future lots. Queue entries preserve their settings at the time they are queued. **Profiles** stores named copies of the saved rules. A loaded profile is a draft until saved.

| Method | Selection and charge |
| --- | --- |
| Sealed second price, proxy maximum | Private maximum. Price is the next qualifying score above the runner-up in the same tier, capped at the offer. The only qualifying bidder pays the floor |
| Sealed first price, open DKP | Highest eligible offer pays its bid. Private revisions use the bidder's prior offer. Public raises compete with the leader in that tier |
| Platinum | Open bidding with a price in pp. No in-game coin transfer |
| Fixed, percentage, attendance | Officers use the external standings to choose a claimant. Fixed and attendance record the minimum. For percentage, enter the externally calculated final price |
| EPGP | Highest effort divided by gear points. Record the gear cost without changing the ratio |
| Priority list, Suicide Kings | Lowest positive list position wins. Remove the winner or move them to the bottom |
| Council, hard reserve | Choose among the claims or require a named recipient |
| Open roll, weighted roll | Highest verified roll, with an optional registered bonus for weighted rolls |
| Main > alt +1, soft reserve, need / greed | Sort rolls by main tier and fewer wins, by reserve, or by the verified need flag respectively |
| DKP then roll | Open DKP. If all bids are gone at review, start a separate free roll |

Claims use the same bid message with a positive placeholder amount. The method determines the charge. Use **Intake** to review server rolls or make a manual entry. An unambiguous 0-to-ceiling roll can prefill the form. Two open lots with the same roll range require manual attribution. Resolve tied results at review. Review is required even when the timer expires.

- **Channels** supports tell, raid, guild, group, say, auction and mapped chat channels. Each source can override the opening floor, fixed or percentage increase, tier threshold, multiples, matching, and location. Zone and distance checks require a present raid member as seen by the receiving officer. Put both officers together for a distance rule.
- **Eligibility** includes main-first or concurrent tiers, attendance, win limits, and an alt cap, penalty, unrestricted access or disabled access. A 20% penalty ranks a 100 DKP offer as 80. Second-price scoring converts back to the smallest whole payable offer. For a required score of 70 that is 88 DKP.
- **Passing** controls withdrawal, leader withdrawal, re-entry and a final lockout. A pass removes the active offer for that lot.
- **Timers** use a fixed duration when quiet time is zero. With a 60-second minimum and 15 seconds of quiet, a valid bid at 55 seconds moves closing to 70 seconds. Invalid bids and passes never extend it. Set an optional hard stop and up to 12 warning times. Extension calls, repeat warnings and final calls are configurable. The manual extension button is separate.

## Two officers

1. Both officers join the same dedicated chat channel in game. Under **Officers** map its name and local number. Rell can use `/1` while Nara uses `/7`. Verify mappings after every channel change. A saved slot does not automatically follow a rejoin.
2. Both officers configure the same lead and second names, enable dual records, check the displayed method and save. Starting from open DKP selects sealed first price and private tells. Choose sealed second price in **Rules** if that is your guild policy. If using attendance, EPGP, priority or roll modifiers, check the optional character settings under Rules → Eligibility on both monitors. Display preferences, site addresses, optional character settings and chat slots stay local.
3. The lead chooses **Propose saved rules**. The second officer reviews the changes before accepting. A changed local baseline requires a fresh proposal. Only future lots use the new settings.
4. Open the lot and choose **Invite monitor**. The second officer checks the specific lot settings and accepts each invitation separately. Multiple pending invitations can coexist. Verify both monitors are ready before inviting bids. The clocks start locally. For a coordinated start, prepare both records with automatic chat disabled and call for bids manually. Only the lead emits automatic calls.
5. Close both records, independently verify or exclude flagged declarations, resolve ties identically and select **Approve and send code** on each side. Check the records and the other officer's identity privately. Confirm the peer's matching code on each side before recording the local award. Only the lead should announce it. If the first message arrived before the other officer closed, resend it.
6. If the records differ, review both histories and the original tells. Reopen on both sides and have the bidder confirm a valid revision or withdrawal. If reconciliation is impossible, cancel and rerun. Neither chat nor a comparison code authenticates a sender. The code is a short checksum and cannot verify authorship.

The original tells remain readable by their recipients. Bidwatch hides private values and orders live private receipts alphabetically. It compares local records without sending the bid list. The in-game channel is visible to its members. English formatted chat can be delayed, dropped, locally reproduced or filtered. Check both logs before awarding.

## Reports and Discord

Select an item or the whole tally. Public reports omit losing offers. Formats include Discord, plain text, player totals and CSV. Managed add-ons may lack direct clipboard access. Use the selectable text or the separate helper. **Export for Discord helper** writes a public `*-report.lua` file under `scripts/config/Bidwatch/`. Never share the separate character state file, which contains private bids.

For a shared destination, the officer with the webhook keeps it private. Other officers can send a public report to the officer channel for review, up to 4,096 bytes per report. The owner verifies it under **Officers**, exports it, and chooses whether to post. No webhook URL travels through Bidwatch. The script does not provide a hosted invitation service.

Run the optional Python 3 helper outside Hailstone, substituting the exported file path.

```text
python tools/report.py path/to/character-report.lua
python tools/report.py path/to/character-report.lua --copy
python tools/report.py path/to/character-report.lua --post
```

The first command previews the report. Copy supports Windows. Posting prompts privately for the URL unless `BIDWATCH_DISCORD_WEBHOOK` is set. Review the destination suffix, message count and text, then type `POST`. The helper disables automatic mentions and requests delivery confirmation using [Discord's webhook API](https://docs.discord.com/developers/resources/webhook#execute-webhook). Check Discord before retrying after any partial delivery.

## Recovery and testing

Upgrading directly from 0.1.0 keeps the original file untouched. New saves use a separate `*-v2.lua` file. Preferences, saved rules, old queue names and awarded items carry over. Start fresh auctions for any unsettled legacy bids. No previous account data or DKP balances are imported. Both officers need the same add-on version.

Character and world settings save after changes, normally within a second. Use `/bidwatch save` before stopping the script. Restarted lots go to review and previous approvals are cleared. Check for missed messages, then reopen if needed. The chat queue is never replayed after restart. Host file limits still apply. Export and keep backups of important results.

Run the following from the repository root.

```text
lua tests/engine.lua
lua tests/chat.lua
lua tests/session.lua
lua tests/profile.lua
lua tests/practice.lua
lua tests/host.lua
python -B tests/report.py
python -B tools/package.py ../hailstone-client/tools/make_addon.py
```

The script tests use synthetic chat, controlled time and a simulated host. The packager validates the archive and writes the unsigned manifest. It does not sign, upload, install or activate the add-on. Before a public release, test two actual clients, server policy, chat formats, raid range checks, zoning and a disposable Discord channel. Sign the release manifest with Hailstone's signing tool offline.
