# Bidwatch

Run concurrent loot auctions on Hailstone. Switch between Auction desk, Multi-lot board and Raid mini without interrupting active bids or timers. Each character keeps its own layout.

**[Get Bidwatch 1.0.0](https://github.com/fryguy503/hailstone-bidwatch/releases/tag/v1.0.0)** · [Player commands](#how-players-bid) · [Officer setup](#collect-loot-from-officer-chat) · [Discord reports](#reports-and-discord)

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
- The original link follows the queue, auction, bid suggestion and in-game award. Discord, clipboard and CSV receive readable names. A name from an older unlinked lot stays plain.

## How players bid

Players can bid in the announced channel without installing Bidwatch. Include the lot number so each bid or withdrawal goes to the right item. Officers running an auction can record their own offers in **Intake** because Bidwatch ignores outgoing chat echoes.

These examples use raid chat and the default commands for lot 6.

| Action | Chat command |
| --- | --- |
| Bid 85 DKP for your main | `/rsay !bid 6 85` |
| Declare Main Trio | `/rsay !bid 6 90 MT` |
| Declare an alt | `/rsay !bid 6 95 Alt` |
| Bid for another character | `/rsay !bid 6 100 MT for Kestrel` |
| Withdraw your offer if allowed | `/rsay !pass 6` |

Use the tag before or after the amount. Omit the recipient when bidding for your own character. Officers verify the declaration and recipient. If the rules allow only higher revisions, a lower offer leaves your previous valid bid in place.

Under **Rules → Triggers**, enter the bid and pass words and choose **Save rules**. For example, set `offer` and `out` to accept `!offer 7 90 MT` and `!out 7`. Each word uses 1–16 ASCII letters or digits, begins with a letter and must be distinct. A leading `!` is optional and letter case is ignored. The number is required so simultaneous lots cannot be confused. Changing defaults leaves queued and open auctions on their original words. **Advanced options → Trigger words for this lot** changes just one auction.

Choose **Fill** on the **Bid** page to use the announced amount, lot, destination and trigger words. The panel previews the outgoing command. If the officer uses custom words and there is no invitation, use the same words in your local rules or type the command in game. Check the channel, lot and amount before sending. Incoming suggestions expire after the initial duration. Enter a lot manually during an extension. **Withdraw #** sends a pass to the original destination of that numbered offer. Each lot has its own shortcut for the current session. Check that your message arrived.

## External DKP and officer review

Use your guild's usual DKP site to check points and eligibility. Add its public HTTPS address under **My view** if you want it visible in the bid and review forms. That address stays local. Bidwatch never contacts the site, links characters, imports balances, reserves points, deducts points or updates a guild database. The ledger records the agreed price for the officer who posts results.

Each sending character gets an independent bid on each lot. A revision changes that sender's offer. Pass removes it. Any character can claim Main, MT (Main Trio) or Alt. At close, officers must check each MT or Alt declaration and each bid for another recipient, including losing offers. Open **Review** to find pending lots. Verify the sender and recipient, or exclude the offer. The winner and payable price are recalculated after an exclusion. **Exclude an ineligible bid** on the lot also covers incorrect ordinary Main offers. Review again after reopening.

No local record can decide whether two characters belong to the same person or whether someone has sufficient DKP across simultaneous auctions. Officers check those cases externally. The default Alt policy is unrestricted. Optional caps, ranking penalties and main-first rules apply to declared bids.

## Collect loot from officer chat

1. Join a dedicated private chat channel in game. Open **Officers** and select **Use for officers** beside that channel. In manual mode, enter its name and current local number, check **Use for officer communication** and save. Link collection is enabled by default once a channel is selected. You can limit collection to named officers.
2. Post one or more real game item links there. Each supported link goes to **Unrolled**, including multiple copies of the same item. Bidwatch ignores plain-text names and links outside the selected channel. **Skip duplicate unrolled item IDs** is optional. Use it only when reposts should be treated as duplicates.
3. **Bid setup** fills the item and lets you choose the method, channels, minimum and clock. **Queue** saves the item with the current rules. **Release** sets one copy aside locally and sends nothing. **Restore** makes that copy available again. Releasing an item is separate from a bidder's `!pass`.
4. Removing a queued copy or cancelling its auction returns it to Unrolled. Confirmed awards are linked to the ledger. Capturing an item never starts a timer or announces it to the raid. Inbox entries stay local to that character and are limited to 500 per night. A new night clears the inbox and queue, so finish outstanding items first.

## Joined channels

Modern and Gamepad read the client's Chat Manager for supported joined names and their current numbers. Open **Officers** to check the list. A name starts with a letter, contains up to 24 ASCII letters, digits, hyphens or underscores, and must differ from the standard destinations. Chat lines cannot add a channel to the list. Choosing a channel for officer sync removes it from the ordinary bid and results pickers. Joining a channel never automatically enables bid intake.

Channel settings refer to names. Bidwatch looks up the local number again before sending each queued line. Leaving a channel removes its destination. If the live list stops updating for three seconds, named sends and intake pause. Recheck the mapping and resend missed messages. When the pack provides no channel data at startup, manual mapping becomes available after three seconds. In manual mode verify your slots after every join, leave and reconnect.

## Simultaneous channels

Every open item has its own lot number, set of accepted channels, announcement channel and clock. For example, take bids on lot 6 in guild chat, lot 7 in raid chat and lot 8 in a joined channel called RaidBids. You can announce lot 8 in guild chat while keeping its bids in RaidBids. In **New lot → Advanced options** uncheck any intake sources you do not want for that item. A joined channel can have a different number on each client.

A bid or pass must include the lot number and arrive on one of its accepted channels. The same sender can bid on all three lots. `!pass 7` in raid chat withdraws only lot 7. The channel filter changes the visible list while every lot continues to run. Keep lot numbers unique across simultaneous auctions.

**Ledger → Start next night** requires every open or review lot to be settled first. It keeps past awards and saved settings. Win counts apply to the sending character for the current night.

## Auction rules

**Save rules** applies to future lots. Queue entries preserve their settings at the time they are queued. **Profiles** stores named copies of the saved rules. A loaded profile is a draft until saved.

| Example method | Selection and charge |
| --- | --- |
| Open DKP | The highest eligible bidder pays their offer. Raises must meet the minimum increase for that tier |
| Platinum | Open bidding with a price in pp. No in-game coin transfer |
| Fixed, percentage, attendance | Officers use the external standings to choose a claimant. Fixed and attendance record the minimum. For percentage, enter the externally calculated final price |
| EPGP | Highest effort divided by gear points. Record the gear cost without changing the ratio |
| Priority list, Suicide Kings | Lowest positive list position wins. Remove the winner or move them to the bottom |
| Council, hard reserve | Choose among the claims or require a named recipient |
| Open roll, weighted roll | Highest verified roll, with an optional registered bonus for weighted rolls |
| Main > alt +1, soft reserve, need / greed | Sort rolls by main tier and fewer wins, by reserve, or by the verified need flag respectively |
| DKP then roll | Open DKP. If all bids are gone at review, start a separate free roll |

Claims use the same bid message with a positive placeholder amount. The method determines the charge. Use **Intake** to review server rolls or make a manual entry. An unambiguous 0-to-ceiling roll can prefill the form. Two open lots with the same roll range require manual attribution. Resolve tied results at review. Review is required even when the timer expires.

- **Channels** supports tell, raid, guild, group, say, auction and mapped chat channels. Each source can override the opening floor, fixed or percentage increase, tier threshold, multiples, matching, and location. Zone and distance checks require a present raid member as seen by the receiving officer.
- **Eligibility** includes main-first or concurrent tiers, attendance, win limits, and an alt cap, penalty, unrestricted access or disabled access. A 20% penalty ranks a 100 DKP offer as 80.
- **Passing** controls withdrawal, leader withdrawal, re-entry and a final lockout. A pass removes the active offer for that lot.
- **Timers** use a fixed duration when quiet time is zero. With a 60-second minimum and 15 seconds of quiet, a valid bid at 55 seconds moves closing to 70 seconds. Invalid bids and passes never extend it. Set an optional hard stop and up to 12 warning times. Extension calls, repeat warnings and final calls are configurable. The manual extension button is separate.

## Share auction rules

Use **Officers** to select the officer channel and save the officer names. Each character can have a different local channel number. Use the same Bidwatch version when sharing rules.

Choose **Check sync** and ask the other officer to select **Reply with status** within 90 seconds. If the saved rules differ, choose **Propose saved rules**. The recipient can review and accept the changes. Run **Check sync** again after saving. Layout preferences, DKP site addresses, character settings and chat slots stay local.

## Reports and Discord

Select an item or **Whole tally** in **Ledger**. Expand **Post awards in game**, select the results channel and confirm the number of lines. Each award gets one public line, including a real link when available. A batch must fit the 40-message chat queue. Use a single award or the exported tally for larger raids. The officer channel is reserved for private coordination.

Public reports omit losing offers. Formats include Discord, plain text, player totals and CSV. Managed add-ons may lack direct clipboard access. Use the selectable text or the separate helper. **Export for Discord helper** writes a public `*-report.lua` file under `scripts/config/Bidwatch/`. Keep the separate character state file private. Only share the exported report.

For a shared destination, the officer with the webhook keeps it private. Other officers can send a public report to the officer channel for review, up to 4,096 bytes per report. The owner verifies it under **Officers**, exports it, and chooses whether to post. No webhook URL travels through Bidwatch. The script does not provide a hosted invitation service.

Download and extract [Bidwatch-Report-1.0.0.zip](https://github.com/fryguy503/hailstone-bidwatch/releases/download/v1.0.0/Bidwatch-Report-1.0.0.zip) to use the optional Python 3 helper outside Hailstone. Run it from the extracted folder, substituting the exported file path.

```text
python tools/report.py path/to/character-report.lua
python tools/report.py path/to/character-report.lua --copy
python tools/report.py path/to/character-report.lua --post
```

The first command previews the report. Copy supports Windows. Posting prompts privately for the URL unless `BIDWATCH_DISCORD_WEBHOOK` is set. Review the destination suffix, message count and text, then type `POST`. The helper disables automatic mentions and requests delivery confirmation using [Discord's webhook API](https://docs.discord.com/developers/resources/webhook#execute-webhook). Check Discord before retrying after any partial delivery.

## Recovery and testing

Upgrading directly from the 0.1.0 development build keeps the original file untouched. New saves use a separate `*-v2.lua` file. Preferences, saved rules, old queue names and awarded items carry over. Start fresh auctions for any unsettled legacy bids. No previous account data or DKP balances are imported.

Character and world settings save after changes, normally within a second. Use `/bidwatch save` before stopping the script. Restarted lots return to review. Check for missed messages, then reopen if needed. The chat queue is never replayed after restart. Host file limits still apply. Export and keep backups of important results.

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

The script tests use synthetic chat, controlled time and a simulated host. The packager validates the archive and writes the unsigned manifest. It does not sign, upload, install or activate the add-on. For a guild rehearsal, open two lots on different channels. Verify that bids and withdrawals reach the correct item, check channel remapping, inspect a socketed item and confirm its links in the opening and award messages. Check settings sync, server policy, raid range checks, zoning and delivery to a test Discord channel.

For release builds, sign the generated manifest outside the repository with Hailstone's signing tool. Use `python -B tools/verify_release.py --help` for the signed installation checks.
