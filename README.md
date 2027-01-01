# MultiCraft Cooldowns

Tracks the crafting cooldowns of all your characters on both WoW accounts, tells you when one is ready and lets you craft it with a click. Built for **WoW Forever** (interface 16001).

> Status: tested in game on WoW Forever live servers by the author, plus a simulated client (`tests/run.lua`). Please report problems as issues, ideally with the output of `/mcc status` and any Lua error text.

## Features

- One window with a progress bar per cooldown, sorted by character or by time, sized automatically to its content
- Tracks Transmute: Arcanite and Legionite, all essence transmutes, Iron to Gold, Mithril to Truesilver, Elemental Fire, Mooncloth, Salt Shaker and the Legacy perk Dedicated Study
- Shared transmute timers are merged into one line
- Detects the cooldowns of each character by itself (known recipes, profession window, crafting)
- Overview window at login: what is ready and when the rest will be
- Popup, chat message and sound when a cooldown becomes ready, only outside of combat
- Automatic sync of both accounts, including characters you have not played this session
- Craft a ready entry with one click
- Minimap button with a counter of ready crafts, drag to move
- Options page for alerts, language and account link
- English and German, follows the game language by default

- Profit per craft and per hour from Auctionator prices (sale after 5% cut minus reagents)
- Right click closes the window
- Resizable overview, adjustable window opacity and scale, badge for characters of the second account

## Installation

Copy the `MultiCraftCooldowns` folder to `<WoW>/_classic_beta_/Interface/AddOns/` on both accounts.

## Setup (once per account)

1. Install MultiCraft Cooldowns on both accounts and open your profession window once on each crafter.
2. Log in to both accounts, target the other character and type `/mcc link` (or `/mcc link First Surname`).
3. Accept the request on the other account. From then on both lists sync automatically.

## Commands

- `/mcc` - open / close the window
- `/mcc options` - open the options
- `/mcc link [First Surname]` - link the other account, without a name it uses your target
- `/mcc sync` - sync now
- `/mcc status` - sync diagnostics
- `/mcc add <spellID>` - track another cooldown spell
- `/mcc remove <spellID>` - stop tracking it
- `/mcc scan` - re-check this character
- `/mcc test` - show a sample alert

Minimap button: left-click window, right-click options. Shift + right-click on an entry stops tracking it.

- `/mcc price` - profit list from Auctionator prices
- `/mcc craftdebug` - diagnostics for click crafting

## Chat output levels

- Minimal - status at login only
- Normal - first sync per login
- Everything - every sync message

## How it works

Cooldowns are read from the game for the character you are logged in with and saved with their ready time. Other characters are counted down with the real clock. The two accounts exchange their own characters with addon messages (whispers between your linked characters, plus a guild message to find the partner again after a relog). Only changed characters are sent. Characters of the other account are shown but never overwrite your own.

## Requirements and limitations

- WoW Forever, both accounts on the same realm and faction, both online for a sync
- Each character has to log in once (or open the profession window) so its cooldowns are known
- Finding the other account again after a relog works best if both are in the same guild
- Blizzard does not allow addons to craft directly: a click passes to the Create button of the profession window, so a recipe may need one extra click to open the profession
- Alerts, crafting and options are disabled during combat
- Missing cooldown: cast it once or add its spell ID with `/mcc add`

## Tests

```
lua5.1 tests/run.lua
```

Runs two simulated clients against a stubbed WoW API (linking, sync, alerts, click actions, profit). It does not replace testing in the game.

## Releases

The addon lives in the repository root. A release zip contains **only the addon** (`MultiCraftCooldowns/...`), not the repository files; this is controlled by [`.pkgmeta`](.pkgmeta). Releases are built by [GitHub Actions](.github/workflows/release.yml) with the [BigWigs packager](https://github.com/BigWigsMods/packager):

```bash
# 1. add the changes to CHANGELOG.md and commit
# 2. tag and push - the workflow builds the zip, publishes the GitHub release
#    and uploads the file to CurseForge
git tag v1.4.2          # v1.4.2-beta / -alpha publishes as beta / alpha
git push origin v1.4.2
```

The version comes from the tag (the TOC contains `@project-version@`, so a copy straight from the repository shows that placeholder). The CurseForge upload needs the repository secret `CF_API_KEY`; the project ID and game versions are read from the TOC. A manual run of the workflow (*Actions, Release, Run workflow*, dry run enabled) only builds the zip and attaches it to the run.

## Privacy

Nothing leaves the game. Data is only sent between your own linked characters through the normal addon message channel and is stored in the addon's SavedVariables file.

## AI disclosure

The code and text were written with the help of an AI assistant (Claude).

## Credits

Inspired by Cooldown Crafter and Forever Crafting Cooldowns. The two-account link follows the idea of Syndicator Link. Unofficial, not affiliated with Blizzard Entertainment. No libraries are bundled.

## Upgrading from CraftWatch

The addon was renamed: folder `MultiCraftCooldowns`, slash commands `/mcc` and `/multicraft` (the old `/cw` is gone). Delete the old `CraftWatch` folder. To keep your data and the account link, rename `WTF/Account/<ACCOUNT>/SavedVariables/CraftWatch.lua` to `MultiCraftCooldowns.lua` before starting the game. The data is migrated automatically. Update both accounts, because the sync protocol name changed too.
