# HUD & MUG System Revamp — Design Spec & Implementation Handoff

- **Status**: **Approved by Joe (2026-12-20)** — ready for implementation on branch `release-3.10.3`.
- **Approved Visual Reference**: Interactive Mockup Studio (`hud-mugs-mockup.html` in the design conversation artifacts, approved as depicted across Open-World War Table, Dungeon & Raid Overlays, Tight Clink-Off-The-HUD + Chain Clinks, and Burst Coalescing/Anti-Spam).
- **Scope**: Fresh overhaul of the Warpath HUD (open-world War Table, Dungeon Overlay, Raid Overlay, shared modular controls), Enemies Nearby detection, Grudge toggle safety, MUG delivery speed, received-only global MUG counting, anti-spam / combat queuing / coalescing, and the unified Tight Clink-Off-The-HUD MUG animation.

Follows `docs/visual-language.md` section **6b (Overlays are not the book)**: dark tooltip backdrop (`0.05, 0.03, 0.02, 0.85`), thin gold edge (`1, 0.82, 0, 0.9`), Blizzard game fonts (`GameFontNormal` / `GameFontHighlightSmall`), grey (`0.63`) for secondary text, warm amber/gold highlights (never neon green, never lighten toward white), modular blocks joined edge to edge.

### Hard Constraints & Explicit User Vetoes (Do Not Violate)
1. **No keybinds / no `Bindings.xml`**: Joe explicitly declined custom keybinds. Toggle HUD via Minimap Shift-left-click / Middle-click, hover `▾`/`×` buttons, right-click menu, and `/warpath table` / `/wpath hud`.
2. **No camera-pan chat messages**: Enemies entering or leaving 25 s grace decay are strictly visual (dimmed rows with age); never print chat text on pan/decay.
3. **No technical timing metrics in UI/chat**: Never display wire latency or queue names (`<10 ms`, `Wire.LIVE`, etc.) in chat lines or toast cards.
4. **No `db.v` bump / zero data loss**: All new SavedVariables keys are strictly additive with safe defaults. Preserve existing `db.mugs.pairs`, `db.hudBoxes`, and `gdb.kos` untouched.
5. **No stealth installs**: Do not copy into `Interface\AddOns\Warpath` until Joe explicitly asks to install/rev a test build.
6. **Lua 5.1 / WoW Forever (`Interface: 16001`)**: No `COMBAT_LOG_EVENT_UNFILTERED`, guard combat-hidden unit values via `ns.Foes.Safe`, never use `local a, b = x and f()` (linted by `check.py`), and keep `M|r` / `M|n` wire formats 100% backwards-compatible with `3.10.2`.

---

## 1. Decided with Joe (2026-12-20)

| Area | Decision |
|---|---|
| **War Table clicks** | Retire right-click → waypoint to last death. **Right-click** opens a compact native context menu (Open Chronicle, Collapse/Hide, Lock Layout, Reset Layout, Replay Tour, Settings). **Left-click** on campaign rows opens Chronicle to this campaign; **left-click** on zone rows opens the World Map / My Lands (drag-guarded). Fix `campRow`/`zoneRow` mouse dead zones. |
| **Easy HUD toggle** | **Without commands:** Shift-left-click or Middle-click the minimap button; hover-only `▾` (collapse to compact strip) and `×` (hide) buttons on the HUD header; right-click menu → Hide. **With commands:** `/warpath table`, `/wpath hud` stay supported. *(No custom keybinds — declined by Joe.)* |
| **Grudge button toggle** | 1-click **toggle** (add / forgive) when actively targeting a player (never via pending-offer fallback). Forgiving keeps a **session restore buffer** so re-clicking the skull (or clicking undo) restores the old encounter log and note intact instead of wiping history. |
| **Enemies Nearby** | Keep WoW Forever's no-CLEU reality honest while fixing the UX: add **25 s grace decay** (dimmed `"seen 8s ago"` rows instead of instant vanish on camera pan), scan **group & cascading targets** (`partyNtarget`, `raidNtarget`, `targettarget`, `focustarget`, `pettarget`, `nameplateNtarget`), optionally ingest nearby guild/ally sightings, and show a quiet hint when enemy nameplates (`V`) are off. |
| **Dungeon & Raid Overlays** | Build a **Dungeon Overlay** (using `Deeds.lua`'s live `run` data: run clock vs PB, bosses, wipes, deaths, mobs, loot/rolls, grudge-in-party popout) and a **Raid Overlay** sharing the same modular shell (bosses cleared tonight, active boss pull count & best pull time, raid wipes/deaths/loot). |
| **Unified Overlay Shell** | Standardize open-world War Table, Dungeon, Raid, and BG HUDs on `HudBoxes` controls (drag, edge snap, Ctrl+wheel 70%–200% scale, Lock Layout, hover `▾`/`×`, right-click menu). Modular pop-out blocks (MUGs, Grudge Offer, Ally Request) dock to **whichever overlay is currently active**. |
| **MUG delivery speed** | Promote live mug raises (`M|r`) to `Wire.LIVE`; let ally mugs (`AM`) jump ahead of bulk catch-up; **exempt mug messages from the `S.inInstance` send freeze**; fix the sharing-off queue clear so party/whisper mugs aren't wiped; tighten `M.PICK` (`1.5 s` → `0.4 s`). |
| **MUG anti-spam & coalescing** | **Per-sender incoming cooldown** (`30 s` for manual toasts, `10 s` for distinct moment kinds, `30 s` `BackOnce` for cheers). Replace 1-slot `local arriving` with a **bounded combat queue** (max 10, deduped, 10 min TTL) that flushes **1.5 s after combat ends**. **Coalesce** same-reason mugs from multiple senders into one card (`"4 mugs from Alice, Bob, Cara +1"`, highest tier icon wins, `[Raise back to all]`). Queue distinct reasons with a `+N more` badge. |
| **MUG display & animation** | **Tight Clink-Off-The-HUD (1.42 s).** Retire the competing neon-green center-screen banner for mugs, and rework the flying HUD clink so it stays punchy, bouncy, and never obnoxious: tight `110 px` arc in (not 1/3 screen), tasteful `54–70 px` mug (not 151 px), squashes into the active HUD's right edge with a physical `3 px` HUD nudge + amber rim flash + starburst + 6–10 foam droplets, triggers the toast card glide-out, does a happy cheers tip-back, and arcs cleanly into the Mug Pip (popping & ticking the global count `+1`). Works against **any** active HUD (War Table, Dungeon, Raid, BG) or directly off the toast card when the HUD is hidden. **Multi-mug bursts play brisk chain-clinks (`0.78 s`) off the card's right edge**, bouncing the card, popping `×N`, and ticking the pip. Offers stay visually quieter. |
| **Interactive Mug Pip & In-Run Moments** | Targeting a companion (group/guild/ally with Warpath) lights up the **Mug Pip** on the HUD header — click it to quick-raise a mug (mirroring the Grudge Skull). Hovering the Mug Pip shows the **last 5 mugs with reasons** from `db.mugs.log` alongside top companions. Allow out-of-combat funny/loot/boss mug offers **inside dungeons & raids** instead of holding all of them until after disband. |
| **MUG counting & scope** | **Received-only (`p.r`)** for the displayed count: sending a mug alone adds `+0`; receiving a toast or a `"Cheers!"` reply adds `+1` (so a mutual toast is `+1` each, never `+2`, and `p.g` stays tracked quietly for ladders/logs). **Account-wide total** on the HUD pip via `WarpathGlobal.mugChars`, while the companion list and recent reasons stay **per-character** (with a `"This character: X · All characters: Y"` line in hover). |

---

## 2. Shared Modular Overlay Shell (`HudBoxes.lua`)

Every live overlay (`WarpathHUD`, `WarpathDungeonHUD`, `WarpathRaidHUD`, and `HudBattle`) registers with one shared controller in `HudBoxes.lua`:

- **Active HUD Anchor (`ns.ActiveHUD()`)**: Returns whichever primary overlay is currently shown (`WarpathHUD` outdoors, `WarpathDungeonHUD` in 5-man, `WarpathRaidHUD` in raid, `WarpathBG` in BG), or `nil` when hidden.
  - Pop-out blocks (`WarpathMugOffer`, `WarpathMugArrive`, `WarpathGrudgeOffer`, `WarpathAllyAsk`) dock below `ns.ActiveHUD()` (unless dragged to their own saved spot). When no primary HUD is shown, they anchor at the War Table's saved top-left (or their own saved spot).
- **Per-context saved position, scale & visibility**:
  - `cfg.hudShown` (World War Table, default `true`), `cfg.dgHud` (Dungeon Overlay, default `true`), `cfg.raidHud` (Raid Overlay, default `true`), `cfg.bgHud` (BG HUD, default `true`).
  - `cfg.hudLocked` (account-wide lock toggle, default `false`): when locked, drag and Ctrl+wheel are disabled, hover no longer swaps to `UI_MOVE_CURSOR`, and hover tooltips drop drag/resize hints.
  - `db.hudCollapsed` (per-context boolean): collapses the primary HUD to a **28 px single-line summary bar** (still shows title, key live metric, mug pip, and expand `▸` button).
- **Hover-only Header Controls** (fade in over `0.15 s` on `OnEnter`, fade out on `OnLeave`, hidden in combat if locked):
  - `▾` / `▸` (14×14, top-right −24, −7): Toggle compact collapsed strip.
  - `×` (14×14, top-right −8, −7): Hide this context's overlay (prints one quiet chat reminder on first hide: `"War table hidden. Shift-click the minimap button or type /wpath hud to bring it back."`).
- **Right-Click Context Menu** (via shared `ns.Menu(owner, title, items)` moved out of `MapButton.lua` or shared from it):
  1. `Open Chronicle` (context-aware: *This campaign* outdoors, *This dungeon* in dungeon, *Dungeons & Raids* in raid, *Battlegrounds* in BG)
  2. `Collapse` / `Expand`
  3. `Hide <Overlay>`
  4. *(separator)*
  5. `[✓] Lock HUD positions`
  6. `Reset box positions & sizes`
  7. `Replay War Table tour` *(outdoors only)*
  8. `Settings`
- **Minimap Button (`Minimap.lua`)**:
  - Left-click: Toggle Chronicle
  - Right-click: Settings
  - **Shift-left-click / Middle-click**: Toggle the active HUD for your current context (World / Dungeon / Raid / BG)
  - Updated tooltip lists all three actions.

### Modular Pop-Out Inventory (Nothing Dropped)
Every existing pop-out box keeps its own dedicated job and docks cleanly to `ns.ActiveHUD()` (or its own dragged spot in `HudBoxes.lua`):
- **`WarpathSightings` (Enemies Nearby)**: Live hostile players + 25 s dimmed grace decay + group targets. Click-to-target only.
- **`WarpathGrudgeOffer`**: Decision box after a PvP death (`[Hold a grudge]` / `[Let it go]`, or multi-attacker checklist). Never folded into Enemies Nearby.
- **`WarpathAllyAsk`**: Incoming Warpath Ally request (`[Accept]` / `[Decline]`). Never folded into Enemies Nearby.
- **`WarpathGrudgeSight`**: 30 s history alert (`killed you 3 times · seen 4s ago`, also covers own-side grudges). Stays its own independent red-bordered modular pop-out anchored beside the active HUD (never folded into Enemies Nearby).
- **`WarpathMugOffer`** & **`WarpathMugArrive`**: MUG prompt and arrival toast cards.

---

## 3. Open-World War Table & Controls (`Hud.lua`, `Grudge.lua`)

### 3.1 Layout & Click Targets (210 × 152 expanded, 210 × 30 collapsed)
- **Title**: `"War Table"` (aligned with `3.10.3` backlog note), with the **Mug Pip** directly right of the title (`+6 px`) and faction crest (`26×26`) at top-right (recedes slightly to alpha `0.35` on hover when `▾`/`×` appear so controls stay crisp and S6-clean).
- **Interactive Regions (no dead zones)**:
  - Child frames `campRow` and `zoneRow` forward `OnDragStart`/`OnDragStop`/`OnMouseWheel` to `S.hud`, and handle `OnMouseUp` (guarded by `not S.hud.dragging and not B.JustDropped(S.hud)`):
    - **Left-click `campRow`**: Opens Chronicle to **Campaigns** (current campaign).
    - **Left-click `zoneRow`**: Opens Chronicle to **Ledger → My Lands** (or opens the World Map on `Shift-click`).
    - **Right-click anywhere on `S.hud` or its rows**: Opens the War Table context menu.
- **Collapsed Strip (210 × 30)**:
  - `War Table  [🍺12]   K 4 · D 1 · 2 foe` (heat border colour still reflects danger/grudge/enemies nearby!).

### 3.2 Grudge Skull Button — Safe 1-Click Toggle
- **States** (`GrudgeAction()`):
  - `target` is another player, not held → `"add"` (bright white skull, tooltip: `"Hold a grudge against <name> · Click to add"`).
  - `target` is another player, **already held** → `"forgive"` (crimson-tinted skull `(1, 0.35, 0.25)`, subtle hover highlight, tooltip: `"Holding a grudge against <name> · Click to forgive"`).
  - No player target, pending offer exists → `"offer"` (white skull, tooltip: `"Hold a grudge against <offer> (last killed you)"` — **never** forgives).
  - Otherwise → `nil` (desaturated, alpha `0.55`).
- **Safe Session Restore Buffer (`Grudge.lua`)**:
  - `local forgiven = {}` keyed by `Plain(full)` stores a deep snapshot `{ full = key, record = r, at = GetTime() }` when `Grudge.Forgive()` runs.
  - Chat prints: `"You forgive <name>. Click the skull again (or /warpath grudge <name>) to restore their record."`
  - If `Grudge.Add(full)` is called later in the same session and `forgiven[Plain(full)]` exists, it **restores the saved record** (preserving `added`, `kills`, `deaths`, `settled`, `note`, `log`, `seen`) and prints `"Restored your grudge against <name> (history kept)."` instead of starting blank.
  - Zero SavedVariables schema change.

### 3.3 Interactive Mug Pip (Symmetry with Grudge Skull)
- Located right of the title on **all** primary overlays (War Table, Dungeon, Raid, BG).
- **Normal state**: Shows `mug` (16×16) + **account-wide received total** (`Mugs.Total()`, summing `r` across `WarpathGlobal.mugChars`) in muted grey (visible once `Mugs.Total() > 0`, **OR** whenever you target a Warpath companion even if total is `0`).
- **Companion-targeted state**: When `UnitExists("target")`, `UnitIsPlayer("target")`, `Mugs.Companion(target)`, and `Mugs.HasWarpath(target)` (and not on your 30 s manual-send cooldown for them):
  - Mug icon lifts to warm bright gold tint + subtle gold highlight ring on hover.
  - Tooltip adds a top gold line: **`"Click to raise a mug to <first name>"`** (plays `/drink` or `/toast` and sends a manual mug immediately!).
- **Enhanced Hover Tooltip** (always):
  - Header: `"Mugs received, all time"` (gold) + reconciliation line (`"This character: 14 · All characters: 22"`, plus `"This campaign: 4"` when `> 0`).
  - **Recent mugs** (last 5 from this character's `db.mugs.log`, newest first): `← Alice · You rolled 99 and still lost · 12m ago` / `→ Bob · Good run in Scholomance · 1h ago`.
  - **Top companions (this character)** (top 5 from `Mates()` sorted by `p.r` received): class-coloured name + received count.

### 3.4 Enemies Nearby (`Hud.lua`) — Better Detection & 25 s Grace Decay
- **Expanded Unit Scan (`Detect()`)**:
  1. `C_NamePlate.GetNamePlates()` (source = `"plate"`, live)
  2. `"target"`, `"focus"`, `"mouseover"` (source = `"direct"`, live)
  3. **New — Group & cascading targets**: `"targettarget"`, `"focustarget"`, `"mouseovertarget"`, `"pettarget"`, `"party1target"`..`"party4target"`, `"raid1target"`..`"raid40target"`, and `unit .. "target"` for each visible nameplate (source = `"group"` / `"indirect"`, live). Deduplicated by `full`.
  4. **New — Nearby shared sightings (optional / future-safe)**: If a guildmate or ally sends a sighting (`S`) within `100 yd` (`ns.WorldXY`), increment a quiet footer indicator (`"+1 reported nearby by guild"`), or list by name once `S` carries optional name/class.
- **Grace Decay (`GRACE = 25` seconds)**:
  - Each entry in `live[full]` stores `seenAt = now` and `inView = true|false` (plus `via` = `"plate"` / `"group"`).
  - When a unit is no longer in `found`, it is **not** deleted immediately. Instead `inView = false`, and it stays in `live` for `GRACE` (25 s) before pruning (or immediately pruned if detected dead via `UnitIsDeadOrGhost`).
  - **Visual treatment**:
    - `inView == true`: Full class colour, bright row, optional subtle `· party` tag if spotted only via `partyNtarget`.
    - `inView == false`: Dimmed to 55% brightness + right-aligned grey age (`"8s"`), sorted **below** currently in-view rows (grudges still float to the top). Still clickable with `/targetexact`!
  - **Heat rule**: Border heat (`HeatLevel`) and `Rising()` count **all entries in `live`** (in-view + fresh grace < 15 s) so panning your camera briefly doesn't flicker the border red → gold → red. **Zero chat output** when enemies enter or leave grace decay.
- **Nameplates-Off Hint**:
  - Check `GetCVar("nameplateShowEnemies") == "0"` on login and zone change. On the War Table's row 6 tooltip (when hovering `"No enemies nearby"`), note: `"Enemy nameplates are off (press V) — only targets and group targets are detected."`

---

## 4. Dungeon Overlay & Raid Overlay (`HudInstance.lua`)

A new focused module `HudInstance.lua` (registered in `HudBoxes.lua`, using the exact same dark tooltip backdrop + gold edge + `GameFontNormal`/`GameFontHighlightSmall` as `Hud.lua`).

### 4.1 Dungeon Overlay (`WarpathDungeonHUD`, 216 × 106 expanded, 216 × 30 collapsed)
Shown automatically when `IsInInstance()` returns `kind == "party"` and `cfg.dgHud ~= false`. Reads live state from `ns.Deeds.Live()` (small read-only accessor exposing `run` and `d.best` from `Deeds.lua`).

```
┌─────────────────────────────────────────┐
│ Scholomance  [🍺18]           [▾] [×]   │  ← Header: Dungeon name (gold) + Mug Pip
│ 14:22  PB 21:05 · ahead          3/6 ☠  │  ← Live run clock (white/green) + PB delta + bosses
│ ─────────────────────────────────────── │  ← Subtle 1 px gold rule (alpha 0.25)
│ Wipes 0   Deaths 0   Mobs 84            │  ← Run telemetry (Wipes turns red if > 0)
│ Loot 4g 18s   Rolls 2/4 won             │  ← Coin+vendor loot + Need/Greed record
└─────────────────────────────────────────┘
```

- **Live Run Clock**: Starts at `run.go` (first fight, matching `Deeds.lua`'s exact clock). Shows `"Ready"` (grey) before first pull. Once moving, ticks every 1 s. If a PB (`d.best`, non-old) exists:
  - Green text while under PB (`14:22  PB 21:05`), amber if within 2 min of PB, muted grey if past PB.
- **Boss Progress (`3/6`)**: Total comes from `DungeonLore.BY[run.id].bosses` (falls back to `"3 bosses"` if unknown custom dungeon).
  - **Hovering the boss count**: Tooltip lists every boss in the dungeon with green `✓` + kill duration (`1:14`) for defeated bosses, and muted grey for remaining bosses.
- **Modular Pop-Out Blocks** (dock cleanly below `WarpathDungeonHUD`):
  1. **Grudge in Party** (if a same-faction grudge is in `party1..4`, slim red-bordered 1-line block: `"<Name> is in your party · grudge"`, dismissible).
  2. **MUG Offer / Arrival blocks** (see §6).
  3. **Boss Split Pop** (brief 6 s toast below the overlay when a boss dies: `"Kirtonos down · 1:12 (new best!)"` — optional/subtle).
- **Right-Click Menu**: Open *this dungeon's page* in the Chronicle, Collapse, Hide Dungeon Overlay, Lock HUD, Reset Layout, Settings.
- **Left-Click body** (drag-guarded): Opens Chronicle directly to this dungeon's page.

### 4.2 Raid Overlay (`WarpathRaidHUD`, 224 × 114 expanded, 224 × 30 collapsed)
Shown automatically when `IsInInstance()` returns `kind == "raid"` and `cfg.raidHud ~= false`. Uses `ENCOUNTER_START` / `ENCOUNTER_END` live state (adding lightweight `run.pull = { id, name, start, n }` and `run.pulls[boss]` tracking in `Deeds.lua`).

```
┌───────────────────────────────────────────┐
│ Molten Core  [🍺18]             [▾] [×]   │  ← Header: Raid name + Mug Pip
│ 4/10 bosses · 1h 12m tonight              │  ← Lockout/night progress + elapsed
│ ───────────────────────────────────────── │
│ Magmadar  ·  Pull #3  (best 2:18)         │  ← Active/last boss + pull count (live timer mid-pull)
│ Wipes 2   Deaths 1   Loot 2 won           │  ← Raid-night summary
└───────────────────────────────────────────┘
```

- **Mid-Combat Behavior**:
  - During an active boss pull (`ENCOUNTER_START` → `ENCOUNTER_END`), the encounter row shows the live pull timer (`Magmadar · Pull #3 · 1:42`) in crisp white; border subtly shifts to warm amber during boss pulls.
  - All incoming mugs **queue silently** during combat; a tiny compact pill appears on the header/edge (`🍺 3`) with zero sound or movement until combat ends!
- **Hover Tooltip**: Lists bosses downed tonight with kill times and pull counts (`Lucifron · 1st pull · 1:38`), plus raid companions who run Warpath.

---

## 5. Fixing MUG Delivery Speed (`Share.lua`, `Allies.lua`, `AlliesSync.lua`, `Mugs.lua`)

### Root Causes Found in 3.10.2 → Concrete Fixes

| Bottleneck in 3.10.2 | Where | Fix |
|---|---|---|
| `Wire.Pump()` halts completely when `S.inInstance == true` | `Share.lua:492` | Allow mug-tagged items (`MG`, `MN`, `AM`) to pump inside instances. Keep open-world PvP (`K`, `D`, `S`, `L`, `H`, `B`, `E`, `F`) paused inside instances as before. |
| `Allies.Whisper()` & `AlliesSync.On()` drop messages when `S.inInstance == true` | `Allies.lua:311`, `AlliesSync.lua:50` | Add an `allowInside` path for `AlliesSync.Mug` so ally mugs work in dungeons, raids, and BGs too (still respecting `Lockdown()`). |
| `M.Send` queues at `Wire.NORMAL`; ally mugs queue at `Wire.ALLY` (queue 4, behind ALL bulk sync and behind ally catch-up!) | `Mugs.lua:735`, `AlliesSync.lua:307`, `Share.lua:353` | Queue live raises (`M|r`, tag `MG`) at **`Wire.LIVE`** (queue 1). For ally raises (`AM`), jump to the front of queue 4 AND let queue 4's live items (`AL`, `AM`) dispatch ahead of `BULK` (queue 3) when tokens permit! |
| `Wire.Pump()` clears the whole queue if `not (cfg.share or AlliesOn())` | `Share.lua:484` | Do not drop `MG` / `MN` party/whisper mugs when guild/ally sharing is off (only respect `cfg.mugOn`). |
| `M.PICK = 1.5 s` adds dead lag to every moment | `Mugs.lua:52` | Lower `M.PICK` from `1.5 s` to **`0.4 s`** (still deduplicates simultaneous events, 3.7× snappier). |
| `M.SCAN = 5 s` delays scan-detected moments | `Mugs.lua:59` | Keep 5 s background poll, but trigger an immediate `M.ScanSoon()` (0.2 s debounce) when `Deeds` closes a run, a boss dies, a roll finishes, or `PLAYER_REGEN_ENABLED` fires after a kill. |
| `Wire.Pump()` only runs every `0.5 s` tick | `Events.lua:286` | `Wire.Send()` already calls `Wire.Pump()` synchronously on enqueue — once `M|r` is `Wire.LIVE` and unblocked in instances, a click on `[Raise a mug]` or `/toast` leaves the client **in the exact same frame (< 10 ms)**! |

---

## 6. Anti-Spam, Combat Queue & Smart Coalescing (`Mugs.lua`, `Gesture.lua`)

### 6.1 Receiver Anti-Spam (`Mugs.lua`)
- `M.IN_MANUAL_CD = 30`: Ignore repeat manual mugs (`kind == "toast"`, `back == false`) from the **same sender** within 30 seconds.
- `M.IN_MOMENT_CD = 10`: Ignore duplicate moment mugs (`same sender + same kind + same detail`) within 10 seconds.
- `M.BACK_DUP = 30`: Existing `BackOnce()` stays (prevents double `"Cheers!"` from whisper + emote).
- Rejected spam is **not** counted in `M.Record`, `M.Log`, or `M.Count` — counters cannot be inflated by macro spam.
- **Sender-side guard too**: Manual quick-raise / `/toast` enforces a 15 s per-target cooldown with a gentle feedback line if spammed.

### 6.2 Bounded Combat Queue (`Mugs.lua`)
- Replace single `local arriving` with `local arriveQ = {}` (`M.ARRIVE_CAP = 10`, `M.ARRIVE_TTL = 600` seconds).
- When `InCombat()` is true:
  - Incoming valid `M|r` is appended to `arriveQ` (deduped by sender+kind+detail).
  - HUD shows a tiny, silent **queued mug badge** beside the Mug Pip (`+3` in warm amber) — **zero sound, zero flash, zero animation during combat**.
- On `PLAYER_REGEN_ENABLED`:
  - Wait **`M.COMBAT_BREATHER = 1.5 s`**. If combat resumes before 1.5 s elapses, cancel the flush and stay quiet.
  - Once clear, flush `arriveQ`: group entries sharing the same `(kind, detail, back)` into **coalesced batches** and hand the first batch to `Gesture.ArriveBatch()`, keeping any remaining distinct batches in the display queue.

### 6.3 Smart Coalescing ("Toast Pile") (`Gesture.lua`)
- **Live arrival while a card is already up**:
  - **Same reason** (e.g., Alice, Bob, Cara, and Dan all click `[Raise a mug]` when you hit 60):
    - **Merge into the open arrival card** instead of clobbering or restarting the flying animation!
    - Sender list grows: `senders = { Alice, Bob, Cara, Dan }`.
    - Tier upgrades to `math.max(cur.tier, new.tier)` (if Dan rolled out a keg, the icon upgrades to the keg with one soft clink!).
    - Subline updates cleanly:
      - 1 sender: `"A mug from Alice"`
      - 2 senders: `"2 mugs from Alice and Bob"`
      - 3 senders: `"3 mugs from Alice, Bob and Cara"`
      - 4+ senders: `"4 mugs from Alice, Bob, Cara +1"` (hover tooltip lists every sender in class colour + their tier!)
    - Sound is throttled to at most once every `2.0 s` during a burst.
    - Timer extends up to `ARRIVE_FOR` (`15 s` — tightened from `20 s`).
    - Button updates to **`Raise back (4)`** — one click raises back to all senders (capped cleanly through `Wire.LIVE` without flooding emote spam: plays one `/drink` emote, sends `M|r|...|back=1` whispers to each sender).
  - **Different reason** while a card is up:
    - Pushed to a bounded display queue (`max 5`); card shows `+1 more` in muted grey at top-right. When you answer or dismiss (or timer ends), the next card glides in smoothly.

### 6.4 Counting Semantics & Account-Wide Total (`Mugs.lua`, `Gesture.lua`)
- **Received-only displayed count**:
  - `G.Raise()` still records `p.g` (`M.Record(who, kind, "gave")`) and logs `"gave"` for the `mugsup` ladder and recent history, **but does not bump the HUD counter or `db.campaign.mugs`**.
  - Only incoming mugs (`M.Record(who, kind, "got")` — both initial toasts and `"Cheers!"` replies back) increment `p.r`, `db.campaign.mugs`, and the HUD counter. One mutual toast yields `+1` for each player instead of `+2`, and unreturned sends add `+0`.
- **Global account total, per-character list**:
  - `db.mugs.pairs` and `db.mugs.log` remain per character (driving the character's companion breakdown and recent list).
  - `WarpathGlobal.mugChars[charKey] = { r = <received>, g = <given>, c = <classToken> }` mirrors each character's totals on login/bind (auto-seeding existing characters from `db.mugs.pairs`) and on every `M.Record()`.
  - `Mugs.Total()` sums `r` across `WarpathGlobal.mugChars` (falling back to the current character's `p.r` sum if `gdb` isn't bound yet); `Mugs.CharTotal()` returns the current character's `p.r` sum for the tooltip's `"This character: X · All characters: Y"` line.

---

## 7. Unified Tavern Toast Animation (`Gesture.lua`, `Overlay.lua`)

### What Is Retired
1. **Retire `Overlay.Cue` for mugs** (the neon-green center-screen spring banner). *Hostile cues* (Grudge Sighted, 5+ Enemies Nearby, Hold a Grudge) and *Ally Request* remain untouched.
2. **Replace the oversized 151 px / 2.85 s / 1/3-screen `Fly()`** (which also turned off inside instances whenever `S.hud` was hidden).

### What Replaces It — "Tight Clink-Off-The-HUD" (`1.42 s`, Works Everywhere)
Keeps all the physical charm, squash-and-stretch, and cheers personality of the mug clinking the HUD, tightened to half the duration, half the size, zero center-screen clutter, and anchored to **whichever HUD is active** (War Table, Dungeon Overlay, Raid Overlay, BG HUD) — falling back to **clinking off the right edge of the toast card itself** if the user hid their HUD:

- **Palette**: Warm amber-gold (`1.00, 0.78, 0.22`) rim pulse settling to Warpath HUD gold (`1.00, 0.82, 0.00, 0.90`), dark tooltip face (`0.05, 0.03, 0.02, 0.90`). **No neon green.**
- **Sizes**: Tier 1 Mug = `54 px`, Tier 2 Two Mugs = `60 px`, Tier 3 Keg = `68 px` (briefly peaking at `1.18×` during the cheers tip — never `151 px`).
- **Exact Arrival Timeline (`1.42 s` entrance, then `15 s` calm hold, `0.25 s` exit)**:
  - `0.00–0.28 s` (**Tight Arc In**): Mug arcs briskly in from `+110 px` right / `+40 px` up (stays beside the HUD, never crosses the player's character), fading in over `0.08 s` and rotating `+28° → -12°`.
  - `0.28–0.42 s` (**HUD CLINK THUNK!**):
    - Mug **squashes into the active HUD's right edge** (`1.22w × 0.80h`, Tier 3 Keg `1.28w × 0.74h`) and plays the tier's quiet clink sound.
    - **Physical HUD reaction**: the HUD nudges `3 px` left (`4.5 px` for Keg) and springs back, its border flashes **warm amber-gold**, `clink.tga` bursts right at the contact point (`74–98 px` additive), and **6–10 bouncy `foam.tga` droplets** spray out with gravity.
    - **Toast card glides out** smoothly (`0.24 s`, `26 px` glide + `5 px` elastic settle) triggered right by the clink.
  - `0.42–0.88 s` (**Rebound & Cheers Tip**): Mug bounces `+14 px` off the HUD edge, lifts slightly to `1.18×`, and gives a crisp happy **cheers tip-back (`+24° → 0°`)**.
  - `0.88–1.42 s` (**Zip-Arc into Mug Pip**): Mug arcs cleanly up and over into the **Mug Pip** on the active HUD header (`size → 15 px`). On arrival at `1.42 s`, the **Mug Pip pops (`1.38× → 1.0×`), flashes gold, and ticks the global counter `+1`**!
  - `Hold (15 s)`: Thin amber progress bar drains gently along the bottom; **hovering pauses the countdown** so you never lose `[Raise back]` mid-click.
  - `Exit (0.25 s)`: Smooth `18 px` slide + alpha `1 → 0`.
- **Multi-Mug Chain Clinks (when a 2nd, 3rd, 4th+ mug merges into an open card)**:
  - Each newly merged mug fires a brisk **mini-mug (`44–52 px`) from `+86 px` right** that **clinks directly off the right edge of the open toast card** (`0.22 s` arc → `0.12 s` squash-clink → `0.44 s` zip into the Mug Pip = `0.78 s` total):
    - Card nudges `3 px` + elastic pop (`1.055×`) + amber rim glow + starburst & foam droplets.
    - Card icon pops (and upgrades tier art if higher tier arrives), `×N` gold badge pops elastically, `+1` floats up, and the Mug Pip pops `+1` when the mini-mug lands.
- **Offer Card (Prompt to *you* to send)**:
  - Visually **quieter** than Arrivals (no flying mug, no HUD nudge, no starburst/foam): muted bronze-gold border (`0.78, 0.64, 0.28, 0.85`), clean `0.24 s` glide-in, `10 s` hold (pauses on hover), `[Raise a mug]` + `[Not now]`.
- **No technical timing metrics in chat**: Raising a mug plays the game's emote silently without printing wire latency or debug timing text.
- **In-Instance Funny/Loot Moments (`Mugs.lua`)**:
  - Allow out-of-combat moment offers inside dungeons and raids for run-relevant moments (`roll99`, `roll1`, `lowwin`, `greed100`, `need100`, `twice`, `lost10`, `epic`, `blue1`, `wipes3`, `dgclear`, `fast`, `lvl`, `class`, `mile`, `first`).
  - Gate still enforces `not InCombat()` (so offers only pop between pulls / while looting bosses), plus existing session/pair caps.

---

## 8. Saved-Data Impact & Backwards Compatibility

- **Zero `db.v` migration needed** — all additions are additive optional keys with safe defaults:
  - `cfg.dgHud` (default `true`), `cfg.raidHud` (default `true`), `cfg.hudLocked` (default `false`)
  - `db.hudCollapsed` (table keyed by context, default `{}`)
  - `db.hudBoxes` already stores per-frame positions & scales by frame name — `WarpathDungeonHUD` and `WarpathRaidHUD` fit directly into the existing table.
  - `WarpathGlobal.mugChars[charKey] = { r, g, c }` (mirrors each character's received/given totals; auto-seeded on first login from existing `db.mugs.pairs`, zero lost data).
- **Wire protocol compatibility**:
  - `M|r` and `M|n` wire formats do **not** change at all — guildmates on `3.10.2` and `3.10.3` interoperate seamlessly. (Speed, instance-sending, and anti-spam/coalescing are all immediate wins on updated clients.)

---

## 9. Implementation & Verification Plan (Handoff to Helium)

Work on branch `release-3.10.3` (currently clean except `docs/backlog.md` and this spec). Run targeted tests after each phase via `python tools/harness/affected.py --run` (or specific `tools/harness/test_*.py` suites); reserve `python tools/harness/run_full.py` for one full pass when all 4 phases are done.

### Phase 1 — MUG Core, Counting & Wire Speed
Files: `Share.lua`, `Allies.lua`, `AlliesSync.lua`, `Mugs.lua`
- **`Share.lua`**:
  - Promote `M|r` (`MG`) to `Wire.LIVE` (queue 1).
  - Exempt mug tags (`MG`, `MN`, `AM`) from the `S.inInstance` halt at `Wire.Pump()` (`Share.lua:492`) and from the `not (cfg.share or AlliesOn())` queue clear (`Share.lua:484`, checking `cfg.mugOn` instead).
  - Allow live ally messages (`AL`, `AM`) at the head of queue 4 (`Wire.ALLY`) to dispatch ahead of `Wire.BULK` (queue 3) when tokens permit.
- **`Allies.lua` & `AlliesSync.lua`**:
  - Add an `allowInside` path for `AlliesSync.Mug` (tag `AM`) so ally mugs send and arrive inside dungeons, raids, and BGs (still respecting `Lockdown()`), and push `AM` to the front of `Wire.ALLY`.
- **`Mugs.lua`**:
  - **Counting & global rollup**: `M.Record(who, kind, dir)` still logs `p.g` for `"gave"` (for ladders/logs), but **only `"got"` increments `p.r` and `db.campaign.mugs`**. Mirror `{ r, g, c }` into `WarpathGlobal.mugChars[charKey]` on login/bind (auto-seeding existing `db.mugs.pairs`) and on every `M.Record`. `Mugs.Total()` sums `r` across `WarpathGlobal.mugChars`; add `Mugs.CharTotal()` for this character's `r` sum; sort `Mates()` by `p.r` (received).
  - **Snappier detection**: Lower `M.PICK` from `1.5` to `0.4`, add `M.ScanSoon()` (`0.2 s` debounce) wired to boss kills, run closes, notable loot rolls, and post-kill `PLAYER_REGEN_ENABLED`.
  - **Anti-spam**: Per-sender incoming cooldowns (`M.IN_MANUAL_CD = 30`, `M.IN_MOMENT_CD = 10`, existing `BackOnce = 30`); rejected spam never calls `M.Record` / `M.Log`. Add 15 s per-target manual send cooldown.
  - **Bounded combat queue**: Replace 1-slot `local arriving` (`Mugs.lua:824`) with bounded `arriveQ` (`M.ARRIVE_CAP = 10`, `M.ARRIVE_TTL = 600`, deduped by sender+kind+detail). Expose `Mugs.QueuedCount()` for the silent HUD `+N` badge during combat. On `PLAYER_REGEN_ENABLED`, wait `M.COMBAT_BREATHER = 1.5 s` (cancel if combat resumes), then group same `(kind, detail, back)` into coalesced batches and hand off to `Gesture.ArriveBatch()`.
  - **In-instance out-of-combat moments**: Allow run-relevant moments (`roll99`, `roll1`, `lowwin`, `greed100`, `need100`, `twice`, `lost10`, `epic`, `blue1`, `wipes3`, `dgclear`, `fast`, `lvl`, `class`, `mile`, `first`) to trigger offers inside dungeons/raids when `not InCombat()`.
  - Keep `"Cheers!"` mug replies silent (resolving the `3.10.3` backlog item cleanly).

### Phase 2 — Tight Clink-Off-The-HUD Animation & Interactive Mug Pip
Files: `Gesture.lua`, `Overlay.lua`, `Hud.lua` (and shared pip helper for `HudInstance.lua` / `HudBattle.lua`)
- **`Overlay.lua`**: Retire `Overlay.Cue` calls for mugs (leave hostile cues and Ally Request untouched).
- **`Gesture.lua`**:
  - Replace the oversized `151 px / 2.85 s` `Fly()` with **Tight Clink-Off-The-HUD (`1.42 s`)** anchored to `ns.ActiveHUD()` (or directly to the toast card's right edge when `ns.ActiveHUD() == nil`):
    - Sizes: `54 px` (Mug), `60 px` (Two Mugs), `68 px` (Keg); `110 px` arc right of HUD edge; `0.28 s` squash-clink with physical `3 px` (`4.5 px` Keg) HUD nudge + warm amber rim flash + `clink.tga` burst (`74–98 px` additive) + `6–10` `foam.tga` droplets; toast card glides out (`0.24 s`) on impact; `0.42–0.88 s` rebound + `+24°` cheers tip (`1.18×` peak); `0.88–1.42 s` zip-arc into the active HUD's Mug Pip, which pops (`1.38×`) gold and ticks `+1`.
  - **Coalescing & Chain Clinks**: `Gesture.ArriveBatch(batch)` / merging into an open card with the same `(kind, detail, back)` fires a brisk `0.78 s` mini-mug (`44–52 px`, `+86 px` start) clinking off the toast card's right edge (`3 px` card nudge, `1.055×` pop, `×N` badge pop, floating `+1`, icon tier upgrade, throttled sound `>= 2.0 s`, timer refreshed to `15 s`, button updated to `Raise back (N)` sending 1 emote + N whispers). Distinct reasons queue (max 5) with a `+N more` indicator.
  - **Hover-pause & calm hold**: `15 s` arrival hold / `10 s` quiet offer hold with thin draining amber progress bar; `OnEnter` pauses countdown and shows full class-colored sender breakdown tooltip on coalesced cards; `OnLeave` resumes.
  - **Interactive Mug Pip**: Shared widget rendered on every active HUD header (visible if `Mugs.Total() > 0` OR targeting a Warpath companion). Displays account-wide total (`Mugs.Total()`), lights up gold when targeting a Warpath companion (click to quick-raise a mug without bumping your own counter), and tooltip shows `"This character: X · All characters: Y"`, last 5 recent mugs from `db.mugs.log`, and top 5 per-character companions sorted by `p.r`. Also renders the silent `+N` amber queued pill beside the pip during combat.

### Phase 3 — War Table UX, Shared Shell, Grudge Toggle & Enemies Nearby
Files: `HudBoxes.lua`, `Hud.lua`, `Grudge.lua`, `Minimap.lua`, `MapButton.lua`, `HudBattle.lua`
- **`MapButton.lua` / shared menu**: Expose `ns.Menu(owner, title, items)` cleanly for HUD context menus.
- **`HudBoxes.lua`**:
  - Add `ns.ActiveHUD()` returning the active primary overlay (`WarpathHUD`, `WarpathDungeonHUD`, `WarpathRaidHUD`, `WarpathBG`) or `nil`.
  - Dock modular pop-outs (`WarpathMugOffer`, `WarpathMugArrive`, `WarpathGrudgeOffer`, `WarpathAllyAsk`, `WarpathGrudgeSight`) to `ns.ActiveHUD()` unless user-positioned.
  - Add shared `cfg.hudLocked` support (disables drag + Ctrl+wheel + move cursor + drag tooltip hints), hover-only `▾`/`▸` collapse & `×` hide header chrome (fading over `0.15 s`), and per-context `db.hudCollapsed`.
  - Ensure `HudBattle.lua` adopts the shared shell controls (`cfg.hudLocked`, hover `▾`/`×`, Mug Pip, right-click menu).
- **`Minimap.lua`**: Add Shift-left-click and Middle-click to toggle the active context's HUD (`World` / `Dungeon` / `Raid` / `BG`), and update the tooltip.
- **`Hud.lua`**:
  - Rename title `"Warpath"` → `"War Table"`.
  - Retire right-click → waypoint to last death. Right-click anywhere opens the War Table context menu.
  - Fix `campRow`/`zoneRow` mouse dead zones (forward drag/wheel to `S.hud`; drag-guarded left-click: `campRow` → Chronicle Campaigns current campaign; `zoneRow` → Chronicle Ledger My Lands, Shift-click → World Map).
  - **Enemies Nearby (`Detect()`)**: Add `GRACE = 25 s` dimmed decay (`inView = false`, sorted below live rows, right-aligned `"8s"` age, zero chat output, immediate prune on `UnitIsDeadOrGhost`), scan group & cascading targets (`party1..4target`, `raid1..40target`, `targettarget`, `focustarget`, `mouseovertarget`, `pettarget`, `nameplateNtarget`, showing subtle `· party` tag when only spotted via group), and add quiet `"Enemy nameplates are off (press V)"` tooltip note when `GetCVar("nameplateShowEnemies") == "0"`.
- **`Grudge.lua`**:
  - 1-click toggle on the War Table skull button when targeting a player (crimson tint when held; never forgives via pending-offer fallback).
  - Add session restore buffer `local forgiven = {}` keyed by `Plain(full)` so re-adding a forgiven player in the same session restores their full encounter record (`added`, `kills`, `deaths`, `settled`, `note`, `log`, `seen`) intact.

### Phase 4 — Dungeon & Raid Overlays
Files: `HudInstance.lua` *(new — add to `Warpath.toc` right after `HudBoxes.lua`)*, `Deeds.lua`, `Events.lua`, `Options.lua`, `Warpath.toc`
- **`Deeds.lua` & `Events.lua`**:
  - Expose read-only `ns.Deeds.Live()` returning active run clock (`run.go`), PB (`d.best`), boss list/kills (`DungeonLore.BY[run.id]`), wipes, deaths, mobs, loot copper & roll wins/total.
  - Add lightweight raid pull tracking (`ENCOUNTER_START` / `ENCOUNTER_END` → `run.pull = { id, name, start, n }`, `run.pulls[boss] = { n, best, cleared }`, raid tonight timer & boss count).
- **`HudInstance.lua`**:
  - Build `WarpathDungeonHUD` (`216 × 106` expanded / `216 × 30` collapsed, gated by `kind == "party"` and `cfg.dgHud ~= false`) with live run clock vs PB colour coding, `X/Y bosses` with full boss-split hover tooltip, wipes/deaths/mobs/loot/rolls, boss-split pop toast, and slim dismissible `"<Name> is in your party · grudge"` pop-out.
  - Build `WarpathRaidHUD` (`224 × 114` expanded / `224 × 30` collapsed, gated by `kind == "raid"` and `cfg.raidHud ~= false`) with bosses cleared tonight, live pull counter + live pull timer + amber combat border during pulls, wipes/deaths/loot, hover boss/companion breakdown, and silent `+N` combat mug queue badge.
  - Register both with `HudBoxes.lua` (drag, snap, Ctrl+wheel scale, Lock Layout, hover `▾`/`×`, Mug Pip, right-click menu, left-click opens Chronicle dungeon/raid view).
- **`Options.lua`**: Add toggles for `Dungeon overlay` (`cfg.dgHud`), `Raid overlay` (`cfg.raidHud`), and `Lock HUD positions` (`cfg.hudLocked`) alongside existing HUD settings (respecting page height caps).

### Verification Checklist (Required Before Handoff Back to Joe)
- Add/update Lua 5.1 harness tests in `tools/harness/` covering:
  1. `M|r` queued at `Wire.LIVE`, `AM` front-of-queue ahead of `BULK`, mug tags exempt from `S.inInstance` freeze & sharing-off clear.
  2. Receiver spam cooldowns (`30 s` manual, `10 s` moment, `30 s` `BackOnce`), rejected spam not counted.
  3. Bounded combat queue (`cap 10`, `10 min` TTL, `1.5 s` breather cancelled on re-entering combat) + same-reason coalescing + distinct-reason queuing.
  4. Received-only counting (`p.r` only, mutual toast = `+1` each) + `WarpathGlobal.mugChars` account rollup & auto-seeding from `db.mugs.pairs`.
  5. Grudge 1-click toggle + session restore preserving `deaths`, `kills`, `note`, `log`.
  6. Enemies Nearby `25 s` grace decay (dimming, sorting, prune on death, zero chat spam) + `partyNtarget` / `targettarget` detection.
  7. Dungeon Overlay & Raid Overlay visibility gating, `Deeds.Live()` clock/PB/bosses, raid `ENCOUNTER_START`/`END` pull tracking, `ns.ActiveHUD()` anchoring & HUD-hidden fallback.
- Run `python tools/harness/affected.py --run` during each phase, and one full `python tools/harness/run_full.py` + `tools/harness/check.py` when complete.
- Do **not** install into `Interface\AddOns\Warpath` until Joe says to rev/install.

---

## 10. In-Dungeon Feedback Round 1 (2026-12-20, Approved on `release-3.10.3`)

1. **Root-cause fixes broadened across the addon**:
   - **Item info (`C_Item.GetItemInfo`) & combat-safe loot value (`Deeds.lua`, `ChronDungeons.lua`)**: Replace nil global `GetItemInfo` with `(C_Item and C_Item.GetItemInfo) or GetItemInfo`, add `BAG_UPDATE_DELAYED` bag-delta tracking (works even during combat chat lockdown; ignores merchant/mail/bank/trade), and optional Auctionator market estimate alongside canonical vendor value.
   - **Boss name canonicalization (`DungeonLore.lua`, `Deeds.lua`, `HudInstance.lua`, `ChronDungeonPage.lua`)**: Normalize shortened `ENCOUNTER_END` names (e.g. `"Kirtonos"` → `"Kirtonos the Herald"`) so live tooltips, boss splits, Chronicle boss tables, and dungeon feats all match cleanly.
   - **Mug Pip full hitbox (`Gesture.lua`)**: Dynamically size the Mug Pip button across all overlays to wrap icon + count + queued badge.
   - **Crisp 1 px dividers (`HudBoxes.lua`, `Hud.lua`, `HudInstance.lua`, `HudRolls.lua`)**: Disable pixel-grid snapping on 1 px gold rules so they stay visible under `SetScale`.
2. **Independent resize & interactive collapsed strip (`HudBoxes.lua`, `HudInstance.lua`)**:
   - Corner drag grip resizes width (and height independently on scrollable boxes like `WarpathRollsHUD`) within bounds; `Ctrl + mouse wheel` remains uniform scale.
   - Collapsed Dungeon/Raid strips render dedicated hoverable Timer, Bosses, and active-Roll buttons placed clear of the `+`/`×` chrome slot so metrics never fade out on hover.
3. **FDJ-friendly configurable sections & richer tooltips (`HudInstance.lua`)**:
   - Right-click `Sections` submenu toggles `Wipes / Deaths / Mobs`, `Loot value`, `Rolls summary`, `Boss-kill split pop-up`, plus a 1-click `FDJ Companion` preset (hides `Loot value`); overlay height compacts dynamically.
   - Row 1 middle space shows active boss pull timer mid-fight (with amber border), or PB / Average run / timed-feat countdown between pulls.
   - Dedicated tooltips for Header (party + Warpath companions + past runs), Timer (first-fight vs door clock, PB, average, mobs/min), Bosses (PB deltas, career bests, multi-wing grouping, live Run Feats), Loot (coin/vendor/AH breakdown), and Rolls (active rolls, Run Roll Karma, click to toggle Roll Tracker).
4. **Native Loot Roll Tracker (`HudRolls.lua` — *Who Rolled What* folded into Warpath)**:
   - Docked modular `WarpathRollsHUD` box (independent W×H resize, scroll, drag/snap, `Auto` / `Always` / `Off` modes per context, click `Rolls` to toggle).
   - Tracks live `START_LOOT_ROLL`, `C_LootHistory`, and `CHAT_MSG_LOOT` rolls with countdown, pending count, Need/Greed/Pass icons, class colors, gold winner band, per-item `-`/`+` collapse, auto-collapse of older items, raid Pass-row folding, and optional combat dimming.
   - **Explicit veto**: No one-click Mug button on roll rows (declined by Joe).
