# Bidwatch

Run concurrent loot auctions on Hailstone. Each character can choose an Auction desk, Multi-lot board or Raid mini while the same bids, clocks and officer records stay active.

Version 0.1.0 is an unsigned local development build. It has offline tests against Lua 5.4 and 5.5. A live raid and server allowlist check are still needed. The script uses Hailstone's Lua and ImGui APIs. It does not modify the client, server, inventory or an external DKP database.

## Try it

1. Extract the **contents** of `Bidwatch-0.1.0.zip` into a new `scripts/lua/Bidwatch/` directory under Hailstone's own data folder. Verify that `scripts/lua/Bidwatch/init.lua` exists. For a source checkout, the contents of `addon/` go in the same directory.
2. Once in world, run `/lua run Bidwatch`. The host must permit scripts and the read, commands, events, chat and UI capabilities. Use `/bidwatch` to show or hide the panel. Enable autorun in Scripts if desired.
3. For a private rehearsal, leave automatic chat sending off. Choose **New lot**, enter an item and open it. Under **Intake**, enter a test sender, Main, and an offer of 45. Record it. Return to **Live**, switch layouts, then close and review. The default single qualifying bid costs the 20 DKP minimum. Use a disposable character profile for test data.
4. Add accounts under **Roster** before testing Main Trio, Alt or balance enforcement. Turn on **Rules → Eligibility → Require a registered account** for a real DKP roster. In casual mode a player missing from the roster can bid for themselves as Main without a balance check.

The opening and result calls are off initially. Use **Rules → Timers** to allow sending from this character. Bid, pass, officer proposal and report-sharing buttons can send chat independently of that setting. The game can refuse or delay chat. Check that messages arrived.

## Personal layouts

| Command | What it opens |
| --- | --- |
| `/bidwatch desk` | Item queue and detailed standings, history, frozen rules, clock and review |
| `/bidwatch board` | One to four columns of concurrent auctions. Inspect a lot to open its desk |
| `/bidwatch mini` | One small window with a lot picker and compact controls |
| `/bidwatch settings` | Startup layout, automatic switching, accents, spacing, alerts, quick bids and confirmations |
| `/bidwatch new Item name` | New lot form with a name filled in |
| `/bidwatch bid 6` | Bid form for lot 6 |
| `/bidwatch rules`, `roster`, `officers`, `intake`, `ledger`, `live` | Open the named page |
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

These are separate examples. Higher-only revisions will reject a lower offer. An ordinary public bid might be `/rsay !bid 7 90 Main`. Omit the recipient when bidding for the sending character. The parser accepts the tag before or after the amount. It checks the declared tier and ownership. A rejected edit leaves the previous valid offer in place.

The **Bid** page can fill in a recognized opening announcement. Verify the sender, channel, lot and officers before sending. Incoming suggestions expire after the initial duration. Enter a lot manually during an extension. **Withdraw last bid** uses its original destination. With two officers, verify both receipts. A queued message still needs confirmation from its recipient.

## Player accounts and DKP

Each account has one main or exactly three mains plus any linked alts. The three mains share one priority tier and one DKP balance. Linked alts draw on the same pool. One player may have one active offer per lot, with separate holds across simultaneous items. Losing, passing or cancelling releases the affected hold. Awards charge the final cost. Balances are local to each monitor.

**Roster → Paste roster or balances** accepts up to 200 comma- or tab-separated rows, without headings or quoting. Use spaces or plus signs between character names within a cell. The fields in order are owner, DKP, mains, alts and attendance percent. The last three are optional. A blank optional cell keeps an existing setting. Edit an account directly to clear its alts.

```text
Mira,160,Mira Kestrel Thorne,Tavi Nox,95
Lyra,200
```

An invalid row rejects the entire batch. Accounts with active bids or passes are locked until their lots are settled. **Ledger → Start next night** requires every lot to be resolved. It clears the queue, holds, passes and nightly win counters while keeping the roster, balances, profiles and ledger.

## Auction rules

**Save rules** applies to future lots. Queue entries take a snapshot when opened. **Profiles** stores named copies of the saved rules. A loaded profile is a draft until saved.

| Method | Selection and charge |
| --- | --- |
| Sealed second price, proxy maximum | Private maximum. Price is the next qualifying score above the runner-up in the same tier, capped at the offer. The only qualifying bidder pays the floor |
| Sealed first price, open DKP | Highest eligible offer pays its bid. Private revisions use the bidder's prior offer. Public raises compete with the leader in that tier |
| Platinum | Open bidding with a price in pp. No in-game coin transfer |
| Fixed, percentage, attendance | Highest available DKP, or attendance-adjusted DKP. Charge the minimum or the rounded-up percentage with a minimum |
| EPGP | Highest effort divided by gear points. Add the configured gear cost |
| Priority list, Suicide Kings | Lowest positive list position wins. Remove the winner or move them to the bottom |
| Council, hard reserve | Choose among the claims or require a named recipient |
| Open roll, weighted roll | Highest verified roll, with an optional registered bonus for weighted rolls |
| Main > alt +1, soft reserve, need / greed | Sort rolls by main tier and fewer wins, by reserve, or by the verified need flag respectively |
| DKP then roll | Open DKP. If all bids are gone at review, start a separate free roll |

Claims use the same bid message with a positive placeholder amount. The method determines the charge. Use **Intake** to review server rolls or make a manual entry. An unambiguous 0-to-ceiling roll can prefill the form. Two open lots with the same roll range require manual attribution. Resolve tied results at review. Review is required even when the timer expires.

- **Channels** supports tell, raid, guild, group, say, auction and mapped chat channels. Each source can override the opening floor, fixed or percentage increase, tier threshold, multiples, matching, and location. Zone and distance checks require a present raid member as seen by the receiving officer. Put both officers together for a distance rule.
- **Eligibility** includes main-first or concurrent tiers, attendance, win limits, and an alt cap, penalty, unrestricted access or disabled access. A 20% penalty ranks a 100 DKP offer as 80. Second-price scoring converts back to the smallest whole payable offer. For a required score of 70 that is 88 DKP.
- **Passing** controls withdrawal, leader withdrawal, re-entry and a final lockout. A pass removes the active offer without spending points.
- **Timers** use a fixed duration when quiet time is zero. With a 60-second minimum and 15 seconds of quiet, a valid bid at 55 seconds moves closing to 70 seconds. Invalid bids and passes never extend it. Set an optional hard stop and up to 12 warning times. Extension calls, repeat warnings and final calls are configurable. The manual extension button is separate.

## Two officers

1. Both officers join the same dedicated chat channel in game. Under **Officers** map its name and local number. Rell can use `/1` while Nara uses `/7`. Verify mappings after every channel change. A saved slot does not automatically follow a rejoin.
2. Both officers configure the same lead and second names, enable dual records, select tell intake and save. Each officer needs the same account data. Roster, balances, display preferences and chat slots stay local.
3. The lead chooses **Propose saved rules**. The second officer reviews the changes before accepting. A changed local baseline requires a fresh proposal. Only future lots use the new settings.
4. Open the lot and choose **Invite monitor**. The second officer checks the policy and accepts. Verify both monitors are ready before inviting bids. The clocks start locally. For a coordinated start, prepare both records with automatic chat disabled and call for bids manually. Only the lead emits automatic calls.
5. Close both records, resolve ties identically and select **Approve and send code** on each side. Check the records and the other officer's identity privately. Confirm the peer's matching code on each side before recording the local award. Only the lead should announce it. If the first message arrived before the other officer closed, resend it.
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

Character and world settings save after changes, normally within a second. Use `/bidwatch save` before stopping the script. Restarted lots go to review and previous approvals are cleared. Check for missed messages, then reopen if needed. The chat queue is never replayed after restart. Host file limits still apply. Export and keep backups of important results.

Run the following from the repository root.

```text
lua tests/engine.lua
lua tests/chat.lua
lua tests/session.lua
lua tests/profile.lua
lua tests/host.lua
python -B tests/report.py
python -B tools/package.py ../hailstone-client/tools/make_addon.py
```

The script tests use synthetic chat, controlled time and a simulated host. The packager validates the archive and writes the unsigned manifest. It does not sign, upload, install or activate the add-on. Before a public release, test two actual clients, server policy, chat formats, raid range checks, zoning and a disposable Discord channel. Sign the release manifest with Hailstone's signing tool offline.
