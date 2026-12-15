# Bidwatch

Run concurrent loot auctions on Hailstone. Each character can choose an Auction desk, Multi-lot board or Raid mini while the same bids, clocks and officer records stay active.

**[Get Bidwatch 1.0.0](https://github.com/fryguy503/hailstone-bidwatch/releases/tag/v1.0.0)** · [Player commands](#how-players-bid) · [Officer setup](#two-officers) · [Discord reports](#reports-and-discord)

A raid leader can run the whole auction. Bidders can join using ordinary chat messages. The optional bidder window prepares bids and withdrawals. Your guild keeps its existing DKP site and officers confirm eligibility.

## Try it

1. On Hailstone’s login screen, open **Add-ons → Find add-ons**. In **Install from a link**, paste `fryguy503/hailstone-bidwatch` and choose **Look**. Check the signed Bidwatch card and install. The signing public key is `c53a3cbf5a41621762b22011ec3f5098967f4c2b7688763aab44c928f969b07f`.
2. Leave **Enabled** on under **My add-ons**. Bidwatch starts when your server permits it. It requests read, commands, events, chat and UI. Use `/bidwatch` to show or hide it. For manual installs under `scripts/lua/Bidwatch/`, keep both UI folders beside `init.lua` and run `/lua run Bidwatch`.
3. On a new character, follow the three-step practice auction or choose **Skip tour**. Open the sample Crown of Starlight, close bidding, then verify Kestrel's MT declaration or exclude it. Confirm the sample award to see who wins. The example has its own bids, clock and ledger. It sends no messages and records no real awards. Finish or skip once per character. Replay it from **My view** or with `/bidwatch tour`. Any real lots keep running during practice.
4. To auction a real item, choose **New lot**, start typing the item name, select a match with **Use**, then choose **Open bidding**. For a linked drop, choose **Unrolled → Bid setup**. New characters start with open raid bidding, a 20 DKP minimum, a 5 DKP minimum raise and 60 seconds on a fixed clock. The highest eligible offer pays its bid, including a sole bidder. The simple form lets you change the channel, minimum, raise and duration for this item. Its announcement destination follows the bid channel.
5. In **Live**, choose **Announce in raid** and confirm when ready. Skip this if you already enabled automatic calls. For lot 1, a player could type `/rsay !bid 1 35`, raise with `/rsay !bid 1 50 MT` or withdraw with `/rsay !pass 1`. At close, check declarations and points with your guild, then confirm **Award**. The result appears in **Ledger**.

**Advanced options** opens the full setup. Changing to an incompatible method or multiple sources makes **Reset to simple rules** replace that lot's draft with the open raid preset. A simple draft keeps your edits when you expand and collapse it. **More** contains review, intake, the ledger, rules, officers, personal settings and the tour. Narrow windows use a page picker. Turn off **Simple interface** in **My view** for the full navigation and setup.

Existing characters retain their settings and skip the automatic tour. To adopt the preset, choose **Rules → Bidding → Load simple defaults → Save rules**, then enable **My view → Simple interface**. A saved custom rule set that needs advanced options still opens in full. Active and queued lots retain their own rules.

The opening and result calls are off initially. Use **Rules → Timers** to allow sending from this character. Explicit announcements, bid, pass, officer sync and result buttons can send chat independently of that setting. The game can refuse or delay chat. Check that messages arrived.

## Personal layouts

| Command | What it opens |
| --- | --- |
| `/bidwatch tour` | Start or replay the practice auction |
| `/bidwatch desk` | Item queue and detailed standings, history, frozen rules, clock and review |
| `/bidwatch board` | One to four columns of concurrent auctions. Inspect a lot to open its desk |
| `/bidwatch mini` | Compact lot picker, or side-by-side officer queue and bidder form in the wide full interface |
| `/bidwatch settings` | Startup layout, automatic switching, accents, spacing, alerts, quick bids and confirmations |
| `/bidwatch new Item name` | New lot form with a name filled in |
| `/bidwatch start` or `/bidwatch start 2` | Immediately open the first queued item or a specified queue position using its saved rules |
| `/bidwatch bid 6` | Bid form for lot 6 |
| `/bidwatch rules`, `unrolled`, `review`, `officers`, `intake`, `ledger`, `live` | Open the named page |
| `/bidwatch save`, `/bidwatch hide` | Save now or hide the window without stopping the clocks |

For automatic switching, set Mini at or below 1 and Board at or above 3 with Auction desk as the base view. The board threshold wins if the thresholds overlap. Choosing a view manually disables both thresholds. Each view has its own window size and position. Auction desk expands for multiple lots. The wide full interface includes direct links to **Bids & raises**, **Timers**, **Presets** and **Discord**. **Intake** is accessible from **Lot tools** or `/bidwatch intake`. In Raid mini, choose an item in the officer queue to fill the bidder form. Only the send buttons transmit an offer. The icons illustrate item categories. Inspect the link to confirm the actual item and augments. Presets under **My view** apply only to this character.

## Find and link the right item

**New lot** suggests up to six matches as you type. An empty search shows unrolled officer drops and items in the open loot window. Type part of a name or an item ID such as `#42` to include carried and banked items, including bags. Use **Refresh items** after moving items. The optional Hailstone lookups are `Corpse`, `Me`, `FindItem` and `FindItemBank`. A server can restrict them. This is a local search. Scripts have no general Barter catalog search.

- **Inspect** requests the native item display in supported Modern and Gamepad packs. When unavailable, **Show link** puts the clickable tag in local chat. Neither action announces the link to anyone else.
- **Use** selects a specific copy. You can also pass one intact item link to `/bidwatch new` if the client preserves the tag. A typed name by itself stays plain text, even when it matches an item. This avoids substituting a different copy or socket configuration.
- The original link follows the queue, auction, officer invitation, bid suggestion, approval comparison and in-game award. Discord, clipboard and CSV receive readable names. A name from an older unlinked lot stays plain.

## How players bid

Players can send plain messages without installing Bidwatch. Officers monitoring their own auction should record their own bids in **Intake**, since outgoing chat echoes are ignored. Always use the lot number. For a two-officer private auction, send the same bid, revision or pass to both officers.

```text
/tell Rell !bid 6 125 MT for Kestrel
/tell Nara !bid 6 125 MT for Kestrel

/tell Rell !bid 6 65 Alt for Tavi
/tell Nara !bid 6 65 Alt for Tavi

/tell Rell !pass 6
/tell Nara !pass 6
```

These are separate examples. Higher-only revisions will reject a lower offer. An ordinary public bid might be `/rsay !bid 7 90 Main`. Omit the recipient when bidding for the sending character. The parser accepts the tag before or after the amount. It checks the message format. Officers check the declaration and recipient. A rejected edit leaves the previous valid offer in place.

Under **Rules → Triggers**, enter the bid and pass words and choose **Save rules**. For example, set `offer` and `out` to accept `!offer 7 90 MT` and `!out 7`. Each word uses 1–16 ASCII letters or digits, begins with a letter and must be distinct. A leading `!` is optional and letter case is ignored. The number is required so simultaneous lots cannot be confused. Changing defaults leaves queued and open auctions on their original words. **Advanced options → Trigger words for this lot** changes just one auction.

Choose **Fill** on the **Bid** page to use the announced amount, lot, destination and trigger words. The panel previews the outgoing command. If the officer uses custom words and there is no invitation, use the same words in your local rules or type the command in game. Verify the sender, channel, lot and officers before sending. Incoming suggestions expire after the initial duration. Enter a lot manually during an extension. **Withdraw #** sends a pass to the original destination of that numbered offer. Each lot has its own shortcut for the current session. With two officers, verify both receipts. A queued message still needs confirmation from its recipient.

## External DKP and officer review

Use your guild's usual DKP site to check points and eligibility. Add its public HTTPS address under **My view** if you want it visible in the bid and review forms. That address stays local. Bidwatch never contacts the site, links characters, imports balances, reserves points, deducts points or updates a guild database. The ledger records the agreed price for the officer who posts results.

Each sending character gets an independent bid on each lot. A revision changes that sender's offer. Pass removes it. Any character can claim Main, MT (Main Trio) or Alt. At close, officers must check each MT or Alt declaration and each bid for another recipient, including losing offers. Open **Review** to find pending lots. Verify the sender and recipient, or exclude the offer. The winner and payable price are recalculated after an exclusion. **Exclude an ineligible bid** on the lot also covers incorrect ordinary Main offers. Review again after reopening.

No local record can decide whether two characters belong to the same person or whether someone has sufficient DKP across simultaneous auctions. Officers check those cases externally. The default Alt policy is unrestricted. Optional caps, ranking penalties and main-first rules apply to declared bids.

## Collect loot from officer chat

1. Join a dedicated private chat channel in game. Open **Officers** and select **Use for officers** beside that channel. In manual mode, enter its name and current local number, check **Use for officer communication** and save. Link collection is enabled by default once a channel is selected. You can restrict it to the two named officers.
2. Post one or more real game item links there. Each supported link goes to **Unrolled**, including multiple copies of the same item. Plain-text names, tells and other channels are ignored. **Skip duplicate unrolled item IDs** is optional. Use it only when reposts should be treated as duplicates.
3. **Bid setup** fills the item and lets you choose the method, channels, minimum and clock. **Queue** saves the item with the current rules. **Release** sets one copy aside locally and sends nothing. **Restore** makes that copy available again. Releasing an item is separate from a bidder's `!pass`.
4. Removing a queued copy or cancelling its auction returns it to Unrolled. Confirmed awards are linked to the ledger. Capturing an item never starts a timer or announces it to the raid. Inbox entries stay local to that character and are limited to 500 per night. A new night clears the inbox and queue, so finish outstanding items first.

## Joined channels

Modern and Gamepad read the client's Chat Manager for supported joined names and their current numbers. Open **Officers** to check the list. A name starts with a letter, contains up to 24 ASCII letters, digits, hyphens or underscores, and must differ from the standard destinations. Chat lines cannot add a channel to the list. Choosing a channel for officer sync removes it from the ordinary bid and results pickers. Joining a channel never automatically enables bid intake.

Channel settings refer to names. Bidwatch looks up the local number again before sending each queued line. Leaving a channel removes its destination. If the live list stops updating for three seconds, named sends and intake pause. Recheck the mapping and resend missed messages. When the pack provides no channel data at startup, manual mapping becomes available after three seconds. In manual mode verify your slots after every join, leave and reconnect.

## Simultaneous channels

Every open item has its own lot number, set of accepted channels, announcement channel and clock. For example, open lot 6 using private tells and raid calls, then lot 7 using Open DKP in raid chat, then lot 8 using Open DKP in a named RaidBids channel with guild calls. In **New lot → Advanced options** uncheck any intake sources you do not want for that item. A joined channel can have a different number on each client.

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

1. Both officers join the same private channel and select it in **Officers**. Rell can use `/1` while Nara uses `/7`. Use the same Bidwatch version on both clients.
2. Both officers configure the same lead and second names, enable dual records, check the displayed method and save. Starting from open DKP selects sealed first price and private tells. Choose sealed second price in **Rules** if that is your guild policy. If using attendance, EPGP, priority or roll modifiers, check the optional character settings under Rules → Eligibility on both monitors. Display preferences, site addresses, optional character settings and chat slots stay local.
3. Run **Check sync**. The other officer chooses **Reply with status** within 90 seconds. A matching reply confirms that the saved auction rules match at that time. A timeout can mean a missed message, a wrong channel or mismatched officer names. If the rules differ, use **Propose saved rules**. The other officer reviews and accepts. Run the check again. Changed local defaults require a fresh proposal.
4. Leave automatic chat off for a coordinated opening. The lead opens a lot and chooses **Invite monitor**. The second officer reviews the item and lot rules in **Officers**, chooses **Start independent record**, then **Send ready** in Live. One identical unrolled link is associated with the accepted item if available. The lead checks for the matching item and rules confirmation, then confirms **Announce in…**. The call includes the remaining time. Both clocks run locally from each officer's start. Readiness confirms the item, rules and round, without comparing bids or synchronizing clocks. Only the lead can issue opening calls in paired mode.
5. Close both records, independently verify or exclude flagged declarations, resolve ties identically and select **Approve and send code** on each side. Check the records and the other officer's identity privately. Confirm the peer's matching code on each side before recording the local award. Only the lead should announce it. If the first message arrived before the other officer closed, resend it. After an award, select it in **Ledger** and use **Resend approval** to send the original code again before starting the next night.
6. If the records differ, review both histories and the original tells. Reopen on both sides and have the bidder confirm a valid revision or withdrawal. If reconciliation is impossible, cancel and rerun. Neither chat nor a comparison code authenticates a sender. The code is a short checksum and cannot verify authorship.

The original tells remain readable by their recipients. Bidwatch hides private values and orders live private receipts alphabetically. It compares local records without sending the bid list. The in-game channel is visible to its members. English formatted chat can be delayed, dropped, locally reproduced or filtered. Check both logs before awarding.

## Reports and Discord

Select an item or **Whole tally** in **Ledger**. Expand **Post awards in game**, select the results channel and confirm the number of lines. Each award gets one public line, including a real link when available. A batch must fit the 40-message chat queue. Use a single award or the exported tally for larger raids. The officer channel is reserved for private coordination.

Public reports omit losing offers. Formats include Discord, plain text, player totals and CSV. Managed add-ons may lack direct clipboard access. Use the selectable text or the separate helper. **Export for Discord helper** writes a public `*-report.lua` file under `scripts/config/Bidwatch/`. Never share the separate character state file, which contains private bids.

For a shared destination, the officer with the webhook keeps it private. Other officers can send a public report to the officer channel for review, up to 4,096 bytes per report. The owner verifies it under **Officers**, exports it, and chooses whether to post. No webhook URL travels through Bidwatch. The script does not provide a hosted invitation service.

Download and extract [Bidwatch-Report-1.0.0.zip](https://github.com/fryguy503/hailstone-bidwatch/releases/download/v1.0.0/Bidwatch-Report-1.0.0.zip) to use the optional Python 3 helper outside Hailstone. Run it from the extracted folder, substituting the exported file path.

```text
python tools/report.py path/to/character-report.lua
python tools/report.py path/to/character-report.lua --copy
python tools/report.py path/to/character-report.lua --post
```

The first command previews the report. Copy supports Windows. Posting prompts privately for the URL unless `BIDWATCH_DISCORD_WEBHOOK` is set. Review the destination suffix, message count and text, then type `POST`. The helper disables automatic mentions and requests delivery confirmation using [Discord's webhook API](https://docs.discord.com/developers/resources/webhook#execute-webhook). Check Discord before retrying after any partial delivery.

## Recovery and testing

Upgrading directly from the 0.1.0 development build keeps the original file untouched. New saves use a separate `*-v2.lua` file. Preferences, saved rules, old queue names and awarded items carry over. Start fresh auctions for any unsettled legacy bids. No previous account data or DKP balances are imported. Both officers need the same add-on version.

Character and world settings save after changes, normally within a second. Use `/bidwatch save` before stopping the script. Restarted lots go to review and previous approvals are cleared. Check for missed messages, then reopen if needed. The chat queue is never replayed after restart. Host file limits still apply. Export and keep backups of important results.

Run the following from the repository root.

```text
lua tests/engine.lua
lua tests/chat.lua
lua tests/channels.lua
lua tests/items.lua
lua tests/officers.lua
lua tests/session.lua
lua tests/profile.lua
lua tests/practice.lua
lua tests/host.lua
python -B tests/report.py
python -B tools/package.py ../hailstone-client/tools/make_addon.py
```

The script tests use synthetic chat, controlled time and a simulated host. The packager validates the archive and writes the unsigned manifest. It does not sign, upload, install or activate the add-on. For a guild rehearsal, use two clients and a test bidder on your target server. Verify the joined list and remapping, inspect a real socketed item, and check its opening and award links in chat. Test a matching sync reply, a deliberate settings mismatch and two simultaneous linked lots. Send different private amounts to the two officers and verify that an award is blocked. Reconcile the records and check both approvals. Verify server policy, raid range checks, zoning and a disposable Discord channel. For release builds, sign the generated manifest outside the repository with Hailstone's signing tool. Use `python -B tools/verify_release.py --help` for the signed installation checks.
