# Bidwatch

Run concurrent loot auctions on Hailstone. Switch between Auction desk, Multi-lot board and Raid mini without interrupting active bids or timers. Each character keeps its own layout.

**[Get Bidwatch 1.2.1](https://github.com/fryguy503/hailstone-bidwatch/releases/tag/v1.2.1)** · [Settings](#find-a-setting) · [Player commands](#how-players-bid) · [Officer setup](#collect-loot-from-officer-chat) · [Discord reports](#reports-and-discord)

A raid leader can run the whole auction. Bidders can join using ordinary chat messages. The optional bidder window prepares bids and withdrawals. Your guild keeps its existing DKP site and officers confirm eligibility.

## Try it

1. Use Hailstone 0.7.5-beta or later for the built-in LuaFileSystem module. On Hailstone’s login screen, open **Add-ons → Find add-ons**. In **Install from a link**, paste `fryguy503/hailstone-bidwatch` and choose **Look**. Check the signed Bidwatch card and install. The signing public key is `c53a3cbf5a41621762b22011ec3f5098967f4c2b7688763aab44c928f969b07f`.
2. Leave **Enabled** on under **My add-ons**. Bidwatch starts when your server permits it. It requests read, commands, events, chat and UI. Use `/bidwatch` to show or hide it. For manual installs under `scripts/lua/Bidwatch/`, keep both UI folders beside `init.lua` and run `/lua run Bidwatch`.
3. On a new character, follow the three-step practice auction or choose **Skip tour**. Open the sample Crown of Starlight, close bidding, then verify Kestrel's MT declaration or exclude it. Confirm the sample award to see who wins. The example has its own bids, clock and ledger. It sends no messages and records no real awards. Finish or skip once per character. Replay it from **Settings → Character → Practice tour** or with `/bidwatch tour`. Any real lots keep running during practice.
4. To auction a real item, choose **New lot**, start typing the item name, select a match with **Use**, then choose **Open bidding**. For a linked drop, choose **Unrolled → Bid setup**. New characters start with open raid bidding, a 20 DKP minimum, a 5 DKP minimum raise and 60 seconds on a fixed clock. The highest eligible offer pays its bid, including a sole bidder. The simple form lets you change the channel, minimum, raise and duration for this item. Its announcement destination follows the bid channel.
5. In **Live**, choose **Announce in raid** and confirm when ready. Skip this if you already enabled automatic calls. For lot 1, a player could type `/rsay !bid 1 35`, raise with `/rsay !bid 1 50 MT` or withdraw with `/rsay !pass 1`. At close, check declarations and points with your guild, then confirm **Award**. The result appears in **Ledger**.

Automatic chat starts off. To send openings, enabled timer calls and awards, turn on **Settings → Timers → Send automatic chat messages**. This character setting takes effect immediately. Manual announcements, bids, passes, officer sync and results can send chat independently. Check that your messages arrived.

Timer messages identify the item even when several auctions share a channel. For example, `Lot #9 [Frostweave Crown] extended, 118s left` and `Lot #9 [Frostweave Crown] bidding closed`. Countdowns and free-roll calls use the same format. Very long names are shortened and names containing unsafe chat substitutions are omitted.

### Review late bids and rolls

Turn on **Settings → Timers → This character only → Record late bids and rolls** to keep a local record during the first 30 seconds after a manual close or timeout. The setting starts off and takes effect immediately. While the lot is in review, open **Auction desk → History** to see **Late bid** and **Late roll** entries, the round and how many seconds late they arrived. They never change the standings, price, officer approvals or award. Bidwatch sends no announcement for them.

Bid messages must meet the lot’s rules. Passes and duplicate echoes are ignored. A server roll has no lot number, so a matching open lot takes priority in Intake. Bidwatch marks a roll late only when exactly one recently closed lot matches the range. It stays unverified and outside Intake. Reopening, cancelling, awarding or restarting ends collection for that round. Each lot keeps its last 100 late entries until the next raid night.

## Find a setting

Open **Settings** in the window header. Choose a section in the sidebar or type a word such as `quiet`, `alt` or `duplicate` in **Search settings** to filter the list. Narrow windows use a section picker at the top. At the smallest width, use the picker alone. **Done** returns you to the previous page.

| Earlier menu | Where to look in Settings | What you can change |
| --- | --- | --- |
| My view | **Personal → Layout** and **Display** | Starting view, automatic switching, spacing, colors and details shown on live lots |
| My view | **Personal → Bids & alerts** and **Character** | Quick bids, confirmations, local warnings, role presets, guild site and practice tour |
| Rules → Bidding, Channels, Triggers | **Auction defaults → Bids & raises**, **Bid channels** and **Trigger words** | Method, pricing, accepted channels, announcement destination and chat commands |
| Rules → Timers, Eligibility, Passing | **Auction defaults → Timers**, **Eligibility** and **Passing** | Deadlines, countdowns, alt limits and withdrawals |
| Rules → Profiles | **Auction defaults → Rule presets** | Store and reuse sets of auction rules |
| Officers | **Officers → Officer channel**, **Officer sync**, **Inbox** and **Activity** | Collect drops, share rules, review requests and check queued messages |

**Personal preferences** apply immediately and save for your character. Use **Save site address** for the optional guild link. Changing a role preset or restoring display defaults leaves auction rules alone.

**Auction defaults** and officer names share one draft. You can move between sections while editing. **Save rules** applies the whole draft to future lots. **Revert** discards pending rule changes across all sections. **Done** keeps pending edits for this session only. Open and queued auctions keep their own rules.

**Window on launch** defaults to **Remember last state**. Bidwatch opens on first use. Close it with **X** or `/bidwatch hide` to keep it hidden next time. Use `/bidwatch` to bring it back. Each character on each server has its own state. Hiding the window keeps auctions running. For a fixed preference, choose **Always open** or **Always hidden** in **Settings → Layout → Window on launch**.

Upgrading from 1.1.0 or earlier? Those versions never recorded the last window state, so existing profiles start hidden once. Type `/bidwatch` to reopen the window. Your saved layouts, auction rules and history carry over.

To switch to simple bidding, choose **Bids & raises → Load simple defaults → Save rules**, then enable **Layout → Simple interface**. A custom method that needs advanced options still opens in full.

## Personal layouts

Click **−** to minimize Bidwatch to a draggable bar. It shows the live count, the next item to close and its countdown. Bids and timers keep running. Click **+** to return to the same page and unfinished form. **Remember last state** also remembers the minimized bar across launches. Raid mini remains a separate layout.

| Command | What it opens |
| --- | --- |
| `/bidwatch tour` | Start or replay the practice auction |
| `/bidwatch desk` | Item queue and detailed standings, history, frozen rules, clock and review |
| `/bidwatch board` | One to four columns of concurrent auctions. Inspect a lot to open its desk |
| `/bidwatch mini` | Compact lot picker, or side-by-side officer queue and bidder form in the wide full interface |
| `/bidwatch minimize` | Show the countdown bar |
| `/bidwatch restore` | Return to the full window |
| `/bidwatch settings` | **Layout** under Personal |
| `/bidwatch rules` | **Bids & raises** under Auction defaults |
| `/bidwatch officers` | **Officer channel** under Officers |
| `/bidwatch new Item name` | New lot form with a name filled in |
| `/bidwatch start` or `/bidwatch start 2` | Immediately open the first queued item or a specified queue position using its saved rules |
| `/bidwatch bid 6` | Bid form for lot 6 |
| `/bidwatch unrolled`, `review`, `intake`, `ledger`, `live` | Open the named page |
| `/bidwatch save`, `/bidwatch hide` | Write saved settings and auction state to disk or hide the window without stopping the clocks. Use **Save rules** to apply a draft |

In **Layout**, choose a base view and set the thresholds under **Automatic switching**. For example, choose Auction desk, set Raid mini at or below 1 live lot and Board at or above 3. You get the desk with two lots. The board wins if the ranges overlap. Choosing a view from **Live** turns both thresholds off. Each view keeps its own window size and position.

For a starting point, choose **Character → Role presets**.

- **Lead preset** opens the full Auction desk and switches to the board at three live lots.
- **Monitor preset** shows Raid mini with zero or one live lot and the board with two or more.
- **Bidder preset** uses the simple Raid mini layout, enables incoming item alerts and asks for confirmation on bids.

The simple interface keeps review, intake and the ledger under **More**. Small windows use a page picker. Turn off **Layout → Simple interface** to show shortcuts to **Bids & raises**, **Timers**, **Presets** and **Discord** in wide windows. Use `/bidwatch intake` for manual entries.

In the wide Raid mini layout, choose an item in the officer queue to fill the bidder form. Click its linked icon to inspect it. Only the send buttons transmit an offer.

## Find and link the right item

**New lot** suggests up to six matches as you type. An empty search shows unrolled officer drops and items in the open loot window. Type part of a name or an item ID such as `#42` to include carried and banked items, including bags. Use **Refresh items** after moving items. The optional Hailstone lookups are `Corpse`, `Me`, `FindItem` and `FindItemBank`. A server can restrict them. This is a local search. Scripts have no general Barter catalog search.

- Bidwatch uses the game's item icons in search results, New lot, Unrolled, queued and active auctions, the bidder form and the ledger. A matching item in loot, bags or the bank can supply an icon. An exact typed name can preview an icon, but only a selected or pasted link identifies a specific copy.
- **Click a linked icon** or choose **Inspect** to open the native item window in supported Modern and Gamepad packs. A chat link can carry an ornament without the base icon. Bidwatch learns the displayed icon for that link after inspection and keeps the icon number with saved drops and awards. Until the art is available, a category illustration fills the space. The practice tour and settings sample also use illustrations.
- When inspection is unavailable, **Show link** puts the clickable tag in local chat. Neither action announces the link to anyone else. Bidwatch never requests an inspection automatically.
- **Use** selects a specific copy. You can also pass one intact item link to `/bidwatch new` if the client preserves the tag. A typed name by itself stays plain text, even when it matches an item. This avoids substituting a different copy or socket configuration.
- The original link follows the queue, auction, bid suggestion and in-game award. Discord, clipboard and CSV receive readable names. A name from an older unlinked lot stays plain.

### Set up one lot

In **New lot**, choose **Advanced options** to customize this auction. Switch tabs without losing the selected item. Narrow windows show a picker in place of the tabs.

- **Auction** sets the item, lot number, method, price and opening time. Leave the lot number at 0 for the next available number.
- **Channels** selects where to accept bids, where to announce and which bid and pass words to use. Check the channels after changing methods.
- **Timing** sets the opening time, quiet period, hard stop and countdown behavior. Save the warning times in **Settings → Timers** before creating a lot.
- **Queue** appears when items are waiting. Choose **Start**, **Remove** or **Up** to manage them. Queued items receive their numbers when they start.

Check the summary beside the form or below it in narrow windows. Choose **Queue** to save the item for later or **Open bidding** to start it now. **Use defaults** reloads your saved auction rules for this item. **Simple bidding** keeps compatible edits. If the button reads **Reset to simple rules**, it replaces this lot's draft with the open raid preset.

## How players bid

Players can bid in the announced channel without installing Bidwatch. Include the lot number so each bid or withdrawal goes to the right item.

**Auctioneers can bid on their own lots.** Type the same commands as everyone else or choose **Bid** on the live lot. The form uses the current offer's channel, recipient and designation when you raise. Bidwatch checks your message when it appears in chat. Check the standings after sending. If a message never appears, use **Intake → Use my name** to record it. Both paths enforce the lot rules. Coordinate lot numbers across auctioneers sharing a channel, since a typed bid identifies only the lot number.

These examples use raid chat and the default commands for lot 6.

| Action | Chat command |
| --- | --- |
| Bid 85 DKP for your main | `/rsay !bid 6 85` |
| Declare Main Trio | `/rsay !bid 6 90 MT` |
| Declare Main Alt when enabled | `/rsay !bid 6 50 MA` |
| Declare an alt | `/rsay !bid 6 95 Alt` |
| Bid for another character | `/rsay !bid 6 100 MT for Kestrel` |
| Withdraw your offer if allowed | `/rsay !pass 6` |

Use the tag before or after the amount. Omit the recipient when bidding for your own character. Officers verify the declaration and recipient. If the rules allow only higher revisions, a lower offer leaves your previous valid bid in place.

Under **Settings → Trigger words**, enter the bid and pass words and choose **Save rules**. For example, set `offer` and `out` to accept `!offer 7 90 MT` and `!out 7`. Each word uses 1–16 ASCII letters or digits, begins with a letter and must be distinct. A leading `!` is optional and letter case is ignored. The number is required so simultaneous lots cannot be confused. Changing defaults leaves queued and open auctions on their original words. **New lot → Advanced options → Channels → Trigger words for this lot** changes just one auction.

Choose **Fill** on the **Bid** page to use the announced amount, lot, destination and trigger words. The panel previews the outgoing command. If the officer uses custom words and there is no invitation, use the same words in your local rules or type the command in game. Check the channel, lot and amount before sending. Incoming suggestions expire after the initial duration. Enter a lot manually during an extension. **Withdraw #** sends a pass to the original destination of that numbered offer. Each lot has its own shortcut for the current session. Check that your message arrived.

## External DKP and officer review

Use your guild's usual DKP site to check points and eligibility. Enter its public HTTPS address under **Settings → Character → Guild DKP site** and choose **Save site address** to show the link in the bid and review forms. That address stays local. Bidwatch never contacts the site, links characters, imports balances, reserves points, deducts points or updates a guild database. The ledger records the agreed price for the officer who posts results.

Each sending character gets an independent bid on each lot. A revision changes that sender's offer. Pass removes it. At close, officers must check each MT (Main Trio), MA (Main Alt) or Alt declaration and each bid for another recipient, including losing offers. Open **Review** to find pending lots. Verify the sender and recipient, or exclude the offer. The winner and payable price are recalculated after an exclusion. **Exclude an ineligible bid** on the lot also covers incorrect ordinary Main offers. Review again after reopening.

### Main Alt priority

Main Alt is off by default. In **Settings → Eligibility → Main Alt (MA) bidding**, choose **Unrestricted**, **Maximum bid** or **Ranking penalty**, then **Save rules**. MA has its own cap or percentage penalty, independent of Alt. Use **New lot → Advanced options → Auction → Bid designations** to change just one item. Update all officers to 1.2.0 before syncing these rules.

**Between Main and Alt** ranks Main and MT first, MA second and Alt third. For example, a 40 DKP Main beats a 60 MA and an 80 Alt. If the Main passes, the MA leads. Each tier has its own minimum raise in open bidding. Switching tags still respects the sender's revision rules. **Same as Main** and **Same as Alt** share the selected tier under your usual priority settings. Check **Bid priority** for the resulting order.

No local record can decide whether two characters belong to the same person or whether someone has sufficient DKP across simultaneous auctions. Officers check those cases externally. The default Alt policy is unrestricted. Optional caps, ranking penalties and main-first rules apply to declared bids.

## Collect loot from officer chat

1. Join a dedicated private chat channel in game. Open **Settings → Officer channel** or **Unrolled → Channel settings** and select **Use for officers** beside that channel. In manual mode, enter its name and current local number, check **Use for officer communication** and choose **Save mapping**. Link collection is enabled by default once a channel is selected. To limit collection to named officers, save their names in **Officer sync** and check **Only from named officers** in **Officer channel**.
2. Post one or more real game item links there. Each supported link goes to **Unrolled**, including multiple copies of the same item. Bidwatch ignores plain-text names and links outside the selected channel. **Skip duplicate unrolled item IDs** is optional. Use it only when reposts should be treated as duplicates.
3. **Bid setup** fills the item and lets you choose the method, channels, minimum and clock. **Queue** saves the item with the current rules. **Release** sets one copy aside locally and sends nothing. **Restore** makes that copy available again. Releasing an item is separate from a bidder's `!pass`.
4. Removing a queued copy or cancelling its auction returns it to Unrolled. Confirmed awards are linked to the ledger. Capturing an item never starts a timer or announces it to the raid. Collected items stay local to that character and are limited to 500 per night. A new night clears the item list and queue, so finish outstanding items first.

## Joined channels

Modern and Gamepad read the client's Chat Manager for supported joined names and their current numbers. Open **Settings → Officer channel** to check the list. A name starts with a letter, contains up to 24 ASCII letters, digits, hyphens or underscores, and must differ from the standard destinations. Chat lines cannot add a channel to the list. Choosing a channel for officer sync removes it from the ordinary bid and results pickers. Joining a channel never automatically enables bid intake.

Channel settings refer to names. Bidwatch looks up the local number again before sending each queued line. Leaving a channel removes its destination. If the live list stops updating for three seconds, named sends and intake pause. Recheck the mapping and resend missed messages. When the pack provides no channel data at startup, manual mapping becomes available after three seconds. In manual mode verify your slots after every join, leave and reconnect.

## Simultaneous channels

Every open item has its own lot number, set of accepted channels, announcement channel and clock. For example, take bids on lot 6 in guild chat, lot 7 in raid chat and lot 8 in a joined channel called RaidBids. You can announce lot 8 in guild chat while keeping its bids in RaidBids. In **New lot → Advanced options → Channels** check only the sources you want for that item. A joined channel can have a different number on each client.

A bid or pass must include the lot number and arrive on one of its accepted channels. The same sender can bid on all three lots. `!pass 7` in raid chat withdraws only lot 7. The channel filter changes the visible list while every lot continues to run. Keep lot numbers unique across simultaneous auctions.

**Ledger → Report options → Start next night** requires every open or review lot to be settled first. It keeps past awards and saved settings. Win counts apply to the sending character for the current night.

## Auction rules

Choose a method in **Settings → Bids & raises**. To reuse a set of rules, choose **Save rules**, open **Rule presets**, enter a name and select **Store saved rules**. You can keep up to 24 presets. **Load** replaces your draft. Review it and choose **Save rules** to apply it to future lots.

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

- In **Bid channels**, choose from tell, raid, guild, group, say, auction and mapped chat channels. Each source can override the opening floor, fixed or percentage increase, tier threshold, multiples, matching, and location. Zone and distance checks require a present raid member as seen by the receiving officer.
- **Eligibility** includes main-first or concurrent tiers, attendance, win limits, and an alt cap, penalty, unrestricted access or disabled access. A 20% penalty ranks a 100 DKP offer as 80. For methods that use attendance, priority, EPGP or roll bonuses, expand **Optional player settings** and choose **Save character settings** to store local values.
- **Passing** controls withdrawal, leader withdrawal, re-entry and a final lockout. A pass removes the active offer for that lot.
- In **Timers**, choose **Fixed deadline** or **Rolling deadline**. With a 60-second opening time and 15 seconds of quiet, a valid bid at 55 seconds moves closing to 70 seconds. Invalid bids and passes never extend it. You can set a hard stop. Enable **Generate automatic timer calls** to enter up to 12 warning times and choose whether to repeat warnings after extensions. To send those calls, also enable **Send automatic chat messages** under **This character only**. The manual extension button is separate.

## Share auction rules

1. Use the same Bidwatch version and select the same channel in **Settings → Officer channel**. Each character can have a different local channel number.
2. In **Officer sync**, enter the officer names in the same order on each client and choose **Save rules**.
3. Choose **Check sync**. Ask the other officer to open **Inbox** and select **Reply with status** within 90 seconds.
4. If the saved rules differ, choose **Propose saved rules**. The recipient can review the differences in **Inbox** and choose **Apply to future lots** or **Decline**. Applying a proposal replaces the current draft. Run **Check sync** again. Layout preferences, DKP site addresses, character settings and chat slots stay local.

Use **Activity** to check the outgoing queue and recent auction events. Clearing the queue cancels all unsent messages, including bids.

## Reports and Discord

Select an item or **Whole tally** in **Ledger**. Expand **Post awards in game**, select the results channel and confirm the number of lines. Each award gets one public line, including a real link when available. A batch must fit the 40-message chat queue. Use a single award or the exported tally for larger raids. The officer channel is reserved for private coordination.

Public reports omit losing offers. Formats include Discord, plain text, player totals and CSV. Managed add-ons may lack direct clipboard access. Use the selectable text or the separate helper. **Export for Discord helper** writes a public `*-report.lua` file under `scripts/config/Bidwatch/`. Keep the separate character state file private. Only share the exported report.

For a shared destination, the officer with the webhook keeps it private. Other officers can send a public report to the officer channel for review, up to 4,096 bytes per report. The owner verifies it under **Settings → Inbox**, chooses **Export received report**, and decides whether to post. No webhook URL travels through Bidwatch. The script does not provide a hosted invitation service.

Download and extract [Bidwatch-Report-1.2.1.zip](https://github.com/fryguy503/hailstone-bidwatch/releases/download/v1.2.1/Bidwatch-Report-1.2.1.zip) to use the optional Python 3 helper outside Hailstone. Run it from the extracted folder, substituting the exported file path.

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
lua tests/icons.lua
lua tests/officers.lua
lua tests/session.lua
lua tests/late.lua
lua tests/profile.lua
lua tests/practice.lua
lua tests/host.lua
python -B tests/report.py
python -B tools/package.py ../hailstone-client/tools/make_addon.py
```

Both UI packs use the Hailstone `hs.UI` catalog and reuse the Chat Window Manager snapshot between channel updates.

The script tests use synthetic chat, controlled time and a simulated host. The packager validates the archive and writes the unsigned manifest. It does not sign, upload, install or activate the add-on. For a guild rehearsal, open two lots on different channels. Verify that bids and withdrawals reach the correct item, check channel remapping, inspect a socketed item and confirm its links in the opening and award messages. Check settings sync, server policy, raid range checks, zoning and delivery to a test Discord channel.

For release builds, sign the generated manifest in the release folder with Hailstone's signing tool. Sign the repository manifest separately with the same key, using the versioned release URL for the package. Use `python -B tools/verify_release.py --help` for the signed installation checks.
