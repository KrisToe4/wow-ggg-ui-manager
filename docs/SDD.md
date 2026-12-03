# Software Design Document (SDD)
## GGG UI Manager (Good Girl Gamer UI Manager)

| | |
|---|---|
| **Version** | 0.21 (draft) |
| **Supersedes** | 0.20 |
| **Audience** | LLM-based coding agents and human reviewers |
| **Platform** | World of Warcraft addon, Lua 5.1, client "WoW Forever" (Interface 16001) |
| **Addon folder** | `GGGUIManager/` |
| **Saved variables** | `GGGUIManagerDB` |
| **Slash commands** | `/ggg`, `/gggui`, and the short forms `/bb`, `/bagbuddy` (Bags, BAG-09) and `/foe`, `/friendorfoe`, `/fb`, `/friendbook` (FriendOrFoe, FOE-01) |
| **Tests** | Plain Lua test runner outside the game, for pure logic (section 9) |

## Test status of this version

Version 0.21 describes the code as it is, and part of it is not yet confirmed in the game. Confirmed by the human on 2026-12-03: the Inventory tab icon with the free slot count, the coloured money, the Objectives summary and Ready to turn in list, quest monsters in the Track list, the info panel for rare beasts, the chat Copy button and window and the drawers in general. Not working: `/ggg layers swap` (LAY-07). Not tested: the game notices in chat, the Zone quests dialog, the info panel for other names, pinning, the party label (OBJ-06), the pet skills option, the Local and Whispers panels, the Tradeskill tools, the damage and threat content of the Battle Report in a real fight (MET-02 to MET-05) and the Battle Report opening when combat starts (MET-08) and the bag key in combat (IVT-10). `docs/PROGRESS.md` holds the list step by step and is the place that is kept up to date.

---

# 0. Document control

## 0.1 How this document is used

This SDD is applied **one step at a time** (section 10). After every step the human reviewer loads the addon in the game, tests it, reads the agent's step report (Appendix A), and decides whether the SDD needs to change **before** the next step starts.

- Every requirement has an ID (for example `MOD-03`). Prompts, tests, step reports and change log entries refer to IDs and never to paraphrases.
- The SDD version is bumped on every change. Each prompt states the SDD version it was written against. If the agent finds the SDD ambiguous or contradictory it **stops and asks** (`AGT-03`). It does not guess.
- Words: **shall** is mandatory. **Should** is a default that may be changed with a recorded decision. **May** is optional.
- This version defines the manager, fifteen modules (section 7) and the settings window with its minimap button (section 7.10). Each is built one step at a time (section 10).

## 0.2 Change log

| Version | Change | Reason |
|---|---|---|
| 0.21 | The Meters module, shown as the Battle Report tab of the left drawer (section 7.17, MET-01 to MET-09). Drawers may move in combat when nothing in the way is protected (INV-14, DRW-05, DRW-09). The bag key opens the combined bag window in combat (IVT-10). The drawer minimap shift was removed (DRW-07). CMD-06 and step 36 updated | The human wanted the game's damage meter and ForeverThreat's basic threat list replaced by one tab, and the bags reachable in combat |
| 0.20 | Catch-up of work built since 0.19: six new modules, Drawers (section 7.11), Chat (7.12), Objectives (7.13), Pets (7.14), Zoning (7.15) and Inventory (7.16). Track gains areas, a viewing panel and quest monsters from Zoning (TRA-09 to TRA-13). Layers gains the swap command and LAY-06 is replaced (LAY-06, LAY-07). The Camp area leaves the Cluster (CLU-25 superseded, CMP-02) and the experience bar is added to the player frame (CLU-28). The combined bag window is closed by default (BAG-15). A new invariant for protected tabs and drawers (INV-14), a note on generated data (STR-10) and a command note (CMD-06). SCP-10, sections 1.2, 3, 6, 7.10, 8, 12 and steps 27 to 35 updated | The SDD had fallen behind the code again. The human asked for the drawers, the chat panels, the pet database, the objectives tab, the zoning actions and the inventory tab, and for many changes to them. Decisions D-048 to D-067, with a correction to D-055 |
| 0.19 | Catch-up of work built since 0.18: three new modules, Party (section 7.7), FriendOrFoe (section 7.8) and Track (section 7.9), and a settings window with a minimap button (section 7.10). The Bags module gains the bank memory (BAG-11 to BAG-14) and a corrected BagBuddy import (BAG-04, BAG-10). Cluster action bars and the pet bar can be dragged (CLU-27). Two new invariants from combat and panel errors (INV-12, INV-13) and INV-01 and INV-03 widened. Camp matches campsite items named with a trailing Kit (CMP-06). SCP-08, SCP-09, SCP-25, CLU-03, CLU-10, CLU-16, CLU-17, sections 1.2, 1.4, 3, 6, 8, 12, 13 and steps 21 to 26 updated | The SDD had fallen behind the code again. The human asked for the party arc, the FriendBook conversion and rename, tracking, a settings window and the bank memory. Decisions D-038 to D-047, with corrections to D-037, D-043, D-044 and D-045 |
| 0.18 | Catch-up of work built since 0.16: sixth module Layers, a probe (section 7.6, step 20). Player area rework (step 19): player cast bar (CLU-26), essential cooldowns row (HUN-18), ammo block beside Feign Death (HUN-11), range bar and shot glow only on the nameplate (HUN-12, HUN-17, HUN-19), Hunter button rows narrower (HUN-15), CLU-19 height. Camp toy button (CMP-13, CMP-14) | The SDD had fallen behind the code. HUN-17 and HUN-18 were referred to but never written. Decisions D-031 to D-036 |
| 0.17 | Fifth module, Bags (section 7.5): the BagBuddy addon converted into a module, step 18. INV-02, INV-03, CMD-01, STR-03 note, sections 1.4 and 13 updated | The human asked to turn BagBuddy into a module and keep it essentially the same (D-037) |
| 0.16 | Feign Death button added to the Hunter button area (HUN-15) and a range and shot timer bar on the target's nameplate (HUN-19, step 17) | The human wants an easy-to-hit Feign Death button and the range and shot timers on the enemy nameplate |
| 0.15 | Hunter button area: aspects and tracking become one area of two rows and a third row of traps is added: HUN-15, HUN-16, CLU-19, step 16 | The human wants aspects and tracking combined and a traps area in the player cluster |
| 0.14 | Camp moves out of the player area into its own area, two buttons wide, between action bar 2 and the player area: CLU-03, CLU-19, CLU-25, CMP-02, CMP-06, CMP-10, step 15 | The human wants the camping buttons in their own place beside the player area. The player area gets its extra row back |
| 0.13 | Target, target of target, focus and focus target frames in the strip above the player and pet areas, in place of the party row: CLU-03, CLU-10, CLU-20 to CLU-24, step 14. Focus frame left-click sets focus and right-click clears it | The human wants the four target frames above the player and pet. Party frames are postponed again and get a new place later |
| 0.12 | Fourth module, Startup (section 7.4): a message in chat at login. Camp corrected from what the human and the game showed: CMP-06, CMP-09, CMP-11, step 12. Step 13 | The human wants a startup module that will later configure things to their liking. The scan in the game showed the real item data |
| 0.11 | Third module, Camp (section 7.3): hearthstone, Cozy Sleeping Bag, campfire and campsite objects, best food and best drink as buttons in a new row under the player area. CMP-01 to CMP-12, CLU-19, step 12 | The human asked for a campfire and food module for every class |
| 0.10 | Range indicator redesigned: nine bands from item ranges and the Auto Shot rule (HUN-12, HUN-13), ammo icon from the equipped slot (HUN-11) | In the game Raptor Strike reported "in range" at every distance, so melee was always lit. Huntmaster's method (item range ladder plus Auto Shot) worked |
| 0.9 | Hunter widgets in the player area, as an experiment: CLU-18, HUN-11 to HUN-14, step 8. Party frames postponed | The human wants an ammo indicator and a range indicator in the player area and expects a lot of trial and error |
| 0.8 | Action bars defined: CLU-11 made specific, CLU-17 added, CLU-03 and layout sizes updated for 3 by 4 bars, steps 6 and 7, section 1.4 question 2 settled | The human asked for the four action bars next, as 3 columns by 4 rows |
| 0.7 | Pet bar defined: CLU-09 made specific, CLU-16 added, step 5. Steps after it renumbered | The human asked for the pet bar next |
| 0.6 | Second module, Hunter (section 7.2): the HunterKit addon converted into a module, and the old addon removed. SCP-07, SCP-24, sections 1.2, 1.4, 3, 7.2, 10 (steps 3 and 4), 13, HUN-01..10 | The human will not use HunterKit outside the UI manager (D-016) |
| 0.5 | Cluster keeps the default frames visible until the human turns hiding on: new `hideDefaults` setting, default off. CLU-04, CLU-15, saved data of 7.1, step 2, section 1.2 | The human does not want Blizzard's frames hidden while the cluster is being built (D-012) |
| 0.4 | First module chosen: Cluster, a replacement player and pet layout at the bottom centre of the screen (section 7.1). SCP-04, SCP-20, SCP-24, SCP-25, sections 1.2, 1.4, 3, 7.1, 10, 13, CLU-01..14 | The human chose the first module. Replacing the default frames is back in scope for this module only (D-010, D-011) |
| 0.3 | TrackingList removed as the first module. SCP-04, SCP-06, SCP-24, sections 1.2, 1.4, 3, 7.1, 10 (steps 1 to 3), 13, TRK-01..10 | The game hides minimap tooltip text from addons ("secret" strings), so the module's only data source does not work (D-009). The first module is to be chosen |
| 0.2 | Scope narrowed to the module manager plus one first module, TrackingList (section 7.1). SCP-04..06, SCP-20, SCP-24, section 1.4, STR-03, MOD-05..07, CMD-05, steps 1 to 3, section 13 | The human restarted the product definition with a smaller start (D-006, D-007) |
| 0.1 | First draft: shell, invariants, module contract, saved data model, step plan | Project start. Step 0 delivers the addon shell and this document |

---

# 1. Purpose, scope and non-goals

GGG UI Manager is the main personal addon for managing the game's user interface. It is the home for the interface features the human builds over time. It starts as an empty shell with a module system, so that each feature is added as one self-contained module without touching the others.

The project is built as real software: a written design, numbered requirements, small reviewed steps, recorded decisions and a version history in Git.

## 1.1 Required capabilities

- **SCP-01** An addon shell that loads cleanly on the target client, owns the saved data and registers one slash command (section 8).
- **SCP-02** A module system (section 7) so features are added as separate files with a common contract.
- **SCP-03** Saved data with defaults, a schema version and ordered migrations (section 6).
- **SCP-04** One first module, **Cluster** (section 7.1): a replacement for the default player frame, pet frame, pet bar, party frames and action bars 1 to 4, laid out as one compact group at the bottom centre of the screen. It is built one piece at a time, starting with the player frame.
- **SCP-05** A module may declare which classes it is for. The manager starts it only for those classes (MOD-06). This is the first small step toward class templates.
- **SCP-07** A second module, **Hunter** (section 7.2): the ammo alert, pet alerts and info, dead zone warning and macros from the personal addon HunterKit, for Hunters only. The HunterKit addon is removed.
- **SCP-08** Three more modules for every class: **Party** (section 7.7), the party members as round portraits on a curved arc. **FriendOrFoe** (section 7.8), the personal addon FriendBook renamed and folded in, with a standalone copy of the same files for other people. **Track** (section 7.9), a list of monsters and players to watch for, also filled from quests.
- **SCP-09** A settings window and a minimap button (section 7.10), so every module's settings are in one place.
- **SCP-10** Six more modules for every class, built around a pair of drawers on the screen edges: **Drawers** (section 7.11), the left and right drawers with their tabs, **Chat** (7.12), replacement chat panels, **Objectives** (7.13), the quest tracker with a summary and a list of quests ready to turn in, **Pets** (7.14), the hunter pet database, **Zoning** (7.15), actions that run when you enter a zone, and **Inventory** (7.16), everything carried, grouped into areas.
- **SCP-06** *(Direction, not a requirement yet.)* The manager will later offer a template system: a base template for all classes and class-specific templates on top of it. Hunter is the first class planned.

## 1.2 Project decisions

- One main addon with internal modules. Features do not become separate addons unless a decision says so.
- Personal use first. The addon targets the human's own client and characters, and public release is not a goal yet.
- No external libraries to start with. A library is added only through a recorded decision.
- Modules are files inside this addon for now (D-001). Whether modules can later be separate addons is a later decision.
- A module that listed tracked creatures was tried and dropped, because the client hides the minimap tooltip text from addons (D-009).
- Cluster builds its own frames and hides Blizzard's. It does not move or restyle Blizzard's frames (D-011).
- Cluster is one module with parts, not one module per part (D-011).
- Cluster leaves the default frames visible until the human turns hiding on (D-012).
- FriendOrFoe is both a module and a separate addon built from the same shared files, so the human can use the module and give the addon to other people (D-042). The shared files are edited only in the addon's own repository and copied into this one.
- Track has its own alert bars and does not depend on FriendOrFoe (D-046).
- The settings window is not a module, and it calls each module's own commands where a command already applies a change properly (D-047).
- The drawers are plain frames that hold a tab's window. Nothing of the game's frames is moved into them (D-049, D-052).
- Chat reads the chat events itself and does not reuse the game's chat frames (D-050, D-061).
- The pet data is copied from a fan site, is generated, and always carries its credit (D-051).
- Zoning is a list of registered actions, not a rule editor (D-053).
- The camp buttons live in the Inventory tab, and Inventory has its own bag slots (D-055, D-056).

## 1.3 Non-goals

- **SCP-20** Overwriting or editing Blizzard's interface code. The addon works with the game's frames through supported calls and hooks. Replacing a default frame means hiding it and building a new one (CLU-04), not editing it. Replacing default pieces other than those listed in section 7.1 is not part of this version.
- **SCP-21** Network access of any kind. WoW addons cannot do it and the addon does not try to work around that.
- **SCP-22** Supporting clients other than the target client until a decision says so.
- **SCP-23** A public release, a packager pipeline and distribution sites. Revisit when the feature set is stable.
- **SCP-24** Listing the objects on the minimap. The game offers no call for it, and the client hides the minimap tooltip text from addons as "secret" strings (D-009).
- **SCP-25** A grid layout, an edit mode, profiles, third-party addon wrappers, and replacing default frames other than those in section 7.1. These were discussed and are deliberately left for later versions. Cluster has one fixed layout and is not user-movable in this version. A settings window was part of this list until version 0.19, when the human asked for it (section 7.10), so it is no longer a non-goal.

## 1.4 Open product questions

These are settled by the human.

1. What is "other information" in the player area and the pet area (CLU-06, CLU-07)? Candidates: level, buffs and debuffs, a cast bar, combo or class resources, a portrait. Nothing beyond name, health and power is planned until the human lists it.
2. *(Settled in 0.8.)* Action bars 1 and 2 sit side by side on the outer left, 3 and 4 side by side on the outer right, each bar 3 columns by 4 rows (CLU-11).
3. Frame sizes and the total width of the cluster. Step 2 uses defaults that the human adjusts after seeing them (CLU-03).
4. Does the cluster show for every class? It does by default. The pet parts only show while there is a pet (CLU-08).
5. This client hides some values from addons as "secret" values (D-009). Which unit values (health, power, names) can addon code read in and out of combat? Step 2 finds out in the game (CLU-12).
6. Which of the remaining personal addons should eventually fold into this one as modules, if any? HunterKit is done (section 7.2), BagBuddy is done (section 7.5) and FriendBook is done as FriendOrFoe (section 7.8).
7. Is a licence needed for the repository, and is it public or private?

---

# 2. Invariants

These rules apply to every step and every file. They are stated once here and other sections refer to them by ID. Several come from problems met in earlier personal addons.

- **INV-01** The addon shall never change a protected frame in combat. This includes Show, Hide, SetPoint, SetAttribute and similar calls on protected frames, on frames that have protected children, and on any frame that a protected frame is anchored to, because the game then treats that frame as protected too (D-045). A protected button that must sit over a plain frame is a child of it but is anchored to the screen. Work that cannot run in combat is queued and runs on `PLAYER_REGEN_ENABLED`.
- **INV-02** The addon shall not taint Blizzard code. It never replaces or overwrites Blizzard functions or secure scripts, never assigns Blizzard functions as scripts on its own frames, and uses `hooksecurefunc` for observation. Anything that acts on protected actions goes through secure templates. The one exception is the Bags module, which replaces Blizzard's bag open and close functions (BAG-06, D-037).
- **INV-03** The addon creates exactly two kinds of globals: the saved variable `GGGUIManagerDB` and the slash command registrations. Everything else is local or lives in the shared `ns` table. Named frames use the `GGGUIManager` prefix, with two recorded exceptions. The FriendOrFoe frames use `GGGFriendOrFoe` because the same files are the standalone addon (FOE-01), and the minimap button is named `LibDBIcon10_GGGUIManager` so minimap collectors find it (CFG-05). The old addons' saved variables (`BagBuddyDB`, `FriendBookDB`) are read only in a session where those addons are loaded, because the game loads a saved variable only for the addon that owns it (BAG-04, FOE-03).
- **INV-04** Saved data is read only after `ADDON_LOADED` for this addon. Defaults are merged without overwriting the user's values. Every change to the saved shape bumps `schemaVersion` and adds a migration (section 6).
- **INV-05** No work runs every frame unless it is throttled. Any `OnUpdate` handler accumulates elapsed time and acts at a fixed interval.
- **INV-06** Memory use is bounded. Caches, histories and queues have a size limit.
- **INV-07** A module that fails shall not stop other modules. Every module call is wrapped, and the failure is shown to the user once with the module name and the error text (MOD-04).
- **INV-08** Any game API that may be missing on the target client is checked before use. The addon prints one clear message when a feature is unavailable instead of raising errors.
- **INV-09** No library or external code is added without a recorded decision, and no code is copied from another addon without a recorded decision that includes its licence.
- **INV-10** The addon loads without errors at the end of every step. No step breaks an earlier step's behaviour.
- **INV-11** User-visible text lives in one place per module so it can be reviewed and later localised.
- **INV-12** A protected frame shall not be listed in `UISpecialFrames`. The game's panel code hides everything in that list when another panel opens, and in combat that hide of a protected frame is blocked and logged as an addon error. A plain, unprotected stand-in frame is listed instead (D-040, BAG-14). A window that is not protected may be listed itself.
- **INV-13** The close button of a window the manager makes hides the window directly. The template's close button goes through the game's panel manager, which does nothing in combat (D-043).
- **INV-14** A drawer, a pinned drawer or a tab window that holds protected buttons is moved, shown, hidden, re-anchored, pinned or redrawn out of combat only. A request made in combat is remembered with `ns:AfterCombat` and carried out when combat ends, and the player is told once (D-058, D-060). A drawer may move in combat when the drawer, the tab's window and the window it replaces all answer `IsProtected` with false (D-071).

---

# 3. Repository structure and hygiene

```text
<repository root>/                     (ggg-ui-manager)
├── .editorconfig
├── .gitignore
├── README.md                          (what it is, how to install and test)
├── CLAUDE.md                          (instructions for the coding agent)
├── docs/
│   ├── SDD.md                         (this document; owned by the human)
│   ├── PROGRESS.md                    (step status and verification notes)
│   └── DECISIONS.md                   (recorded decisions, D-001 onward)
└── GGGUIManager/                      (the addon; this folder is what the game loads)
    ├── GGGUIManager.toc
    ├── Core.lua                       (shell: saved data, module registry, slash command)
    ├── Config/                        (the settings window and the minimap button, section 7.10: Config.lua, Panels.lua, Minimap.lua)
    ├── Textures/                      (images the addon needs: Disc.tga and Ring.tga, the Party masks)
    └── Modules/
        ├── Drawers/                   (tenth module, section 7.11: Drawers.lua)
        ├── Chat/                      (eleventh module, section 7.12: Chat.lua, Panel.lua)
        ├── Objectives/                (twelfth module, section 7.13: Objectives.lua, Window.lua, ZoneQuests.lua)
        ├── Pets/                      (thirteenth module, section 7.14: Data.lua (generated), Pets.lua, Skills.lua, Window.lua)
        ├── Zoning/                    (fourteenth module, section 7.15: Zoning.lua, Actions.lua)
        ├── Inventory/                 (fifteenth module, section 7.16: Inventory.lua, Tools.lua, Window.lua)
        ├── Party/                     (seventh module, section 7.7: Party.lua, Member.lua)
        ├── FriendOrFoe/               (eighth module, section 7.8: Module.lua and shared files copied in by a script)
        ├── Track/                     (ninth module, section 7.9: Track.lua, Quests.lua, Bars.lua, Scanner.lua, Window.lua, Info.lua)
        ├── Hunter/                    (second module, section 7.2: Hunter.lua, Ammo.lua, Pet.lua, DeadZone.lua, Macros.lua)
        ├── Layers/                    (sixth module, section 7.6: Probe.lua)
        ├── Bags/                      (fifth module, section 7.5: Bags.lua, Window.lua, Filters.lua, Pinned.lua, SellList.lua, NewItems.lua, Bank.lua)
        └── Cluster/                   (first module, section 7.1; one file per part, added step by step)
            ├── Cluster.lua            (module registration, container, layout)
            ├── PlayerFrame.lua        (added in step 2)
            └── UnitFrame.lua, PetFrame.lua, PetBar.lua   (added in steps 3 and 5)
```

The `Cluster/` folder is added in step 2. A `tests/` folder is added at the repository root by the first step that has pure logic (TST-02).

- **STR-01** The addon folder name, the `.toc` file name and the `## SavedVariables` name stay in step: `GGGUIManager`, `GGGUIManager.toc`, `GGGUIManagerDB`.
- **STR-02** The repository root is not the addon folder. The addon is installed by linking or copying `GGGUIManager/` into the game's `Interface\AddOns` folder (README).
- **STR-03** Each module is one file or one folder under `GGGUIManager/Modules/`, listed in the `.toc` after `Core.lua`. Load order in the `.toc` is the only ordering mechanism.
- **STR-04** `## Interface:` is `16001` unless a decision changes the target client.
- **STR-05** `.gitignore` excludes editor files, OS files, scratch output and local test results. It does not exclude `docs/` or any `SDD_v*.md` snapshot.
- **STR-06** Files are UTF-8 with LF line endings in the repository (`.editorconfig`). Lua uses 4 spaces.
- **STR-07** When the human asks for an SDD change, the previous version is saved as `docs/SDD_v<old>.md` first.
- **STR-08** `Config/` holds the settings window and the minimap button. It is listed in the `.toc` right after `Core.lua` and is not a module (CFG-01).
- **STR-09** The files in `Modules/FriendOrFoe/` other than `Module.lua` are generated copies of the shared files in the separate repository `ggg-friendorfoe`. They carry a first line that says so and are never edited here. A script in that repository copies them (FOE-01).
- **STR-10** `Modules/Pets/Data.lua` is generated from the Beastmaster site, carries its credit in its first lines and is never edited by hand. Updating it means reading the site again (D-051).

---

# 4. Technology defaults

| Concern | Default |
|---|---|
| Language | Lua 5.1 as embedded in the game |
| Client API | Mainline style Blizzard code with Interface 16001. The reference UI source is kept locally at `WoW Addons/wow-ui-source` and is a close but not identical match |
| Namespace | The shared `local addonName, ns = ...` per file |
| Saved data | `GGGUIManagerDB` (account wide), with per-character data under `GGGUIManagerDB.chars` if a decision adds it |
| UI | Blizzard templates and frames. No UI library |
| Time | `GetTime()` for intervals, `time()` for stored timestamps |
| Timers | `C_Timer.After` and `C_Timer.NewTicker` |
| Syntax check | `luaparser` in a Python virtual environment, run by the agent after edits |
| Tests | Plain Lua (section 9) |

---

# 5. Addon lifecycle and composition

- **LIF-01** Load order: the `.toc` lists files. `Core.lua` loads first and defines the namespace helpers. Module files load after it and call `ns:RegisterModule`.
- **LIF-02** On `ADDON_LOADED` for this addon, the saved variable is created if missing, migrated, then merged with defaults, and published as `ns.db`.
- **LIF-03** On `PLAYER_LOGIN`, every registered module is started in registration order: `Init(settings)` first, then `Enable()` if the module's saved `enabled` flag is true.
- **LIF-04** A module's saved settings live at `ns.db.modules[<ModuleName>]`. A missing entry is created with `enabled = true`.
- **LIF-05** Modules communicate through the shared `ns` table and through events they register for themselves. A module never reaches into another module's private locals.
- **LIF-06** Work that must wait for combat to end uses one shared pattern (a queue run on `PLAYER_REGEN_ENABLED`) that is added to `Core.lua` by the first step that needs it (INV-01).

---

# 6. Saved data model

```text
GGGUIManagerDB = {
    schemaVersion = 1,
    modules = {
        ["<ModuleName>"] = { enabled = true, ...module settings },
    },
    config = {
        panel = "general",                       -- the settings section that was open last
        window = nil,                            -- { point, relativePoint, x, y } of the settings window
        minimap = { hide = false, angle = 215 }, -- the minimap button (CFG-05)
    },
}
```

- **DAT-01** `schemaVersion` is an integer. Version 1 is the shell's initial shape.
- **DAT-02** Migrations are functions keyed by the version they upgrade to, run in order from the saved version plus one up to the current version (`Core.lua`, `migrations`).
- **DAT-03** Defaults are merged after migration, copying only missing keys (INV-04).
- **DAT-04** A module owns its own settings table and documents its shape in this section when it is added.
- **DAT-05** Nothing derived or recomputable is saved. Only the user's choices and data that cannot be rebuilt.
- **DAT-06** `config` holds the settings window and minimap button state and belongs to `Config/` (CFG-01). It is merged with defaults like the rest (DAT-03).

---

# 7. Module contract

A module is a table registered with `ns:RegisterModule(name, module)`.

| Function | When | Purpose |
|---|---|---|
| `Init(settings)` | Once, at login | Build frames, read settings, hook what is needed. Does not change what the player sees yet |
| `Enable()` | At login if enabled, and when the user turns the module on | Start showing or doing the module's work |
| `Disable()` | When the user turns the module off | Stop and undo what `Enable` did as far as the game allows |

- **MOD-01** `name` is unique. A duplicate name is a programming error and fails loudly at load.
- **MOD-02** All three functions are optional.
- **MOD-03** A module that cannot fully undo its work on `Disable` says so, and the user is told a reload is needed.
- **MOD-04** Core calls every function through `pcall`. A failure prints the module name, the function and the error, and the module is treated as failed for that step (INV-07).
- **MOD-05** A module registers its own slash sub-command through `ns:RegisterCommand(name, handler, helpText)`. Core adds this helper in step 1 (CMD-05).
- **MOD-06** A module may set a `classes` field, a list of class tokens such as `{ "HUNTER" }`. Core skips `Init` and `Enable` for a character whose class is not in the list, and `/ggg modules` shows it as "not for this class". A module with no `classes` field is for every class.
- **MOD-07** The module registry does not decide what the module is for. Class templates (SCP-06) are a later layer on top of `classes` and are not designed yet.

## 7.1 Module: Cluster

The first module. It replaces the default player frame, pet frame, pet bar, party frames and action bars 1 to 4 with new ones, laid out as one compact group at the bottom centre of the screen. The names are Blizzard's own: PlayerFrame, PetFrame, PetActionBar, PartyFrame, and the action bars called Action Bar 1 to Action Bar 4 (the main bar, the bottom left bar, the bottom right bar and the right bar).

### Layout

```text
                  [ Target ][ Target's ][ Focus  ][ Focus's ]
                  [        ][ target   ][        ][ target  ]
 +-----------+-----------+------+----------+----------+-----------+-----------+
 | Action    | Action    | Camp | Player   | Pet      | Action    | Action    |
 | Bar 1     | Bar 2     |      | frame    | frame    | Bar 3     | Bar 4     |
 |           |           |      | and info | and info |           |           |
 |           |           |      |          | Pet bar  |           |           |
 +-----------+-----------+------+----------+----------+-----------+-----------+
   outer left  outer left  camp   inner     inner      outer right outer right
                                  left      right
```

- **CLU-01** The module is registered as `Cluster`. It has no `classes` field, so it is for every class (MOD-06).
- **CLU-02** One container frame holds everything. It is anchored to the bottom centre of `UIParent` and the parts are positioned inside it (section 7.1, layout).
- **CLU-03** Parts sit in this order from left to right: action bars 1 and 2 side by side (outer left), the Camp area (CLU-25), the player frame and its information (inner left), the pet frame, its information and the pet bar (inner right), action bars 3 and 4 (outer right). The strip above the player and pet area holds the target frames (CLU-20). The party members are placed by the Party module in an arc above the strip (CLU-10, section 7.7). Frame sizes and the cluster width are defaults in one table at the top of the file and are adjusted after the human sees them in the game.
- **CLU-04** To replace a default frame, the module builds its own and, when `hideDefaults` is on (CLU-15), hides Blizzard's frame. It never edits or re-skins Blizzard's frame. The hide method is recorded as a decision because it must not taint (INV-02).
- **CLU-15** The setting `hideDefaults` is off by default. While it is off, Blizzard's frames are left alone and the new frames show beside them. `/ggg cluster hide on` and `/ggg cluster hide off` change it. Turning it on hides the default frames, and turning it off restores them only after a reload (MOD-03).
- **CLU-05** The layout is fixed in this version. There is no edit mode and no user dragging (SCP-25).

### Parts

- **CLU-06** Player frame: the player's name, health and power, built on a secure unit button for `player` so that clicking and the right-click menu work (INV-02). More information is added when the human lists it (section 1.4, question 1). Under the unit frame sits the player's cast bar (CLU-26).
- **CLU-07** Pet frame: the same for `pet`. The pet's happiness and other information are added when the human lists them.
- **CLU-08** The pet frame and the pet bar are shown only while the player has a pet, and the container does not move when they appear or disappear.
- **CLU-09** Pet bar: the pet's ten action slots, built on secure action buttons of the game's `pet` action type, in one row under the pet frame inside the inner right area. Each button shows the action's icon, its cooldown, a highlight while the action is active (for example the current stance) and a small mark when auto-cast is allowed or on. Left-click uses the action, right-click toggles auto-cast, and hovering shows the game's tooltip for the action.
- **CLU-16** The pet bar is shown only while the player has a pet, by a secure state driver, so it appears and goes in combat without addon code touching it (INV-01, CLU-13). Empty slots are shown empty. Dragging pet actions is described in CLU-27. Key bindings on the new buttons are not part of this version. The game's own pet bar key bindings keep working.
- **CLU-10** Party frames: not part of Cluster. The strip they were reserved in holds the target frames (CLU-20). The Party module (section 7.7) places the party members in an arc just above the target of target and focus frames, and hides the default party frame with the other default frames (CLU-15).
- **CLU-20** Target frames: one part, `TargetFrames`, builds four frames for the units `target`, `targettarget`, `focus` and `focustarget`, in the strip above the player and pet areas. Target and its target are above the player area and focus and its target are above the pet area, side by side, each half the area's width less half a gap. The strip is 44 px high.
- **CLU-21** Each is a secure unit button, so clicking works in combat (INV-02). Left-click targets the unit and right-click opens its menu, except on the focus frame (CLU-22). Target, target of target and focus target show only while their unit exists, using the game's secure unit watch, so they appear and go in combat without addon code (CLU-13).
- **CLU-22** The focus frame is always shown. With no focus it is dim and reads "No focus" and "Left-click to set". Left-click runs `/focus`, which makes the current target the focus, replacing an existing one. Right-click runs `/clearfocus`. Both are secure macros and work in combat. The frame does not target the focus or open the unit menu.
- **CLU-23** Each frame shows the unit's name, a health bar with the health text, and one small line such as `Level 25 Elite Beast` for a creature or `Level 60 Hunter` for a player, with `??` for a level the game reports as -1. The bar is red for an enemy and green otherwise. Health and names are passed straight to the bar and text (CLU-12). The small line is built only from values that are readable, and the parts that are not are left out. Updates come from unit events (INV-05).
- **CLU-24** The default `TargetFrame` and `FocusFrame` are hidden under CLU-15. Their target of target frames are their children and go with them.
- **CLU-25** Camp area: a column two buttons wide and as tall as the main area, between action bar 2 and the player area. It is an area of Cluster named `camp`, and the Camp module fills it (CMP-02). The area is 46 px wide (two 22 px buttons and a 2 px gap) and about 154 px high, which holds 6 rows of 22 px buttons.
- **CLU-26** Player cast bar: part of the `PlayerFrame` part, a 14 px high bar the full width of the player area, 2 px under the unit frame (so under the power bar). It shows the spell name on the left and the seconds left on the right, gold for a cast and blue for a channel, and fills as the cast goes (a channel empties). It listens to the player's cast events (start, stop, failed, interrupted, delayed and the channel events) and moves its fill only while a cast shows. Cast times are read in a guarded call, and a value the game hides as a secret value (CLU-12) leaves the bar hidden. It is a plain frame, so it works in combat. Blizzard's `PlayerCastingBarFrame` is in the hide list under CLU-15. `Cluster.PLAYER_CAST_H` (16 px, the bar and its gap) tells the Hunter parts how far to move down (HUN-18).
- **CLU-27** Dragging: the action bar buttons and the pet bar buttons pick up and drop actions like the game's own bars. A button is picked up on a drag with the left or right mouse button when the game's Lock Action Bars setting is off or the pickup key (Shift by default) is held, using `PickupAction` (action bars) or `PickupPetAction` (pet bar), and a carried action is dropped onto a button with `PlaceAction` (action bars) or by picking the pet action up again (pet bar). The lock setting is read from `Settings.GetValue("lockActionBars")` in a guarded call, with the console variable as a fallback. The code is plain `OnDragStart` and `OnReceiveDrag` scripts and writes nothing to the game's own bars (D-039).
- **CLU-11** Action bars 1 to 4: secure action buttons of the `action` type bound to the same action slots as Blizzard's bars, so the same abilities and macros show. Each bar is a grid of 3 columns and 4 rows, numbered across and then down:

  ```text
   1  2  3
   4  5  6
   7  8  9
  10 11 12
  ```

  The bars sit side by side: bars 1 and 2 on the outer left (bar 1 outermost) and bars 3 and 4 on the outer right (bar 4 outermost). The slots are Blizzard's: bar 1 is slots 1 to 12, bar 2 (the bottom left bar) is 61 to 72, bar 3 (the bottom right bar) is 49 to 60 and bar 4 (the right bar) is 25 to 36. Bar 1 does not page in this version, so it always shows slots 1 to 12 and does not change for forms, stealth, stances or vehicles.
- **CLU-18** Cluster tells other modules when it is built. `Cluster:OnBuilt(func)` calls `func(container, areas)` once the container and the parts exist, or at once if they already do. Other modules use it to place widgets in the free space of an area, for example the Hunter widgets under the player frame (HUN-14). The widgets are not secure frames, so they can change in combat.
- **CLU-19** Cluster exposes the next free row of the player area: `areas.player.nextY` holds the offset under the last widget row placed there, and a module that adds a row reads it and then advances it by the row height and gap. Camp no longer uses it (CLU-25). The main area is the height of the action bars plus 58 px, which holds the player cast bar (CLU-26), the cooldown row and the three Hunter button rows (HUN-15, HUN-18).
- **CLU-17** Each action button shows the icon, the cooldown, the item count or charges, the key binding text, the macro name, grey when the action is unusable, red when the target is out of range, and the game's tooltip. Cooldown and count values may be hidden "secret" values in combat, so cooldowns are set from the game's duration object and counts as text without comparing them (CLU-12). Proc glow, equipped and active borders and spell flyouts come in step 7. Key bindings stay on the game's own bar commands, so the keys keep working and the new buttons only show the key text. Dragging actions onto and off the new buttons is described in CLU-27.

### Behaviour that applies to every part

- **CLU-12** Health, power and names read from game units may be "secret" values on this client, which addon code cannot compare, format or do arithmetic on. Every read is checked with `issecretvalue` before any other use. A secret value is passed straight to a status bar or font string and nothing else is done with it. Step 2 reports in the game which reads work in and out of combat.
- **CLU-13** Creating, showing, hiding or moving any secure frame is not done in combat (INV-01). Work that comes up in combat, such as a pet appearing, is queued and runs when combat ends (LIF-06). Frames that need to change in combat are changed through secure state drivers or attributes set before combat.
- **CLU-14** The module's frames use the `GGGUIManagerCluster` name prefix (INV-03). Updates are driven by unit events for the displayed unit, not by an `OnUpdate` scan (INV-05).

**Saved data** (`ns.db.modules.Cluster`): `{ enabled = true, hideDefaults = false, showLayout = true }` for now. `showLayout` shows or hides the placeholder boxes that mark the layout areas. Settings are added to this section as each part needs them (DAT-04).

**Changes in 0.20.** The Camp area (CLU-25) no longer exists. The Camp module's buttons moved into the Inventory tab (D-055, CMP-02), so the Cluster no longer reserves the 46 px column and is that much narrower, and CLU-03 no longer lists it. The action bars sit on the bottom edge of the Cluster, 58 px lower, and the player and pet areas keep their place (step 60). **CLU-28** The experience bar is the name area of the player frame: a rested bar under an earned bar, both status bars, growing from left to right behind the name, with the level there too (D-048). The earned bar and the quest bar have explicit frame levels above the frame so the earned bar draws over the rested bar.

**Known limitations.** The default frames come back only after a reload when the module is disabled (MOD-03). A fixed layout will not suit every screen size and resolution. Spell and ability tooltips, cooldown text and range colouring on the new action bars are added with the action bar step.

---

## 7.2 Module: Hunter

The second module. It is the HunterKit addon converted into a module. It is for Hunters only.

- **HUN-01** The module is registered as `Hunter` with `classes = { "HUNTER" }` (MOD-06). Its parts are separate files that add themselves to the module and share its settings and alert helper.
- **HUN-02** Ammo alert. While a ranged weapon is equipped, the player is warned at three levels: low at `warn` ammo (default 200), critical at `critical` (default 50), and none left or none equipped. The count includes ammo in bags. The first check after login is silent. An alert fires only when the level gets worse.
- **HUN-03** Pet alerts. The player is told when the pet becomes unhappy and when the pet gains training points to spend. `/ggg hunter pet alerts` turns them on or off.
- **HUN-04** Pet info. `/ggg hunter pet` prints the pet's name, level, family, happiness and training points to spend.
- **HUN-05** Dead zone warning. A box says "DEAD ZONE" while the target can be attacked, is inside the game's close range check (about 9.9 yards) and is outside Raptor Strike's range. It checks at most 10 times a second (INV-05). `/ggg hunter deadzone on|off|unlock|lock` turns it on or off and moves it. Its position is saved.
- **HUN-06** Macros. `/ggg hunter macros` creates or rewrites the character macros HKAttack, HKMend, HKFollow and HKStay. It does nothing in combat. The macro names are kept so macros already on action bars keep working.
- **HUN-07** Every command is under `/ggg hunter` (CMD-05): `ammo`, `ammo <warn> <critical>`, `pet`, `pet alerts`, `deadzone`, `macros`. The old `/hk` command no longer exists.
- **HUN-08** Pet happiness comes from the shared helper `ns.GetPetMood()` in `Core.lua`, which uses `C_PetInfo.GetPetHappiness` and the pet's damage bonus (D-015). The Cluster pet frame uses the same helper.
- **HUN-09** HunterKit's tracking list is not carried over. It depended on reading minimap tooltip text, which the client hides from addons (D-009).
- **HUN-10** The HunterKit addon is removed from `Interface\AddOns` once this module is in place. A backup copy is kept outside the game folder. The saved data of HunterKit (`HunterKitDB`) is not migrated, because the defaults are the same as the module's.

### Experimental widgets (step 8)

These are an experiment. How they look and work will change as the human tries them, so the requirements are deliberately loose and the step is repeated until the human is happy (section 10, step 8).

- **HUN-11** Ammo indicator: a block 34 px wide and as tall as the three button rows (74 px), in the player area directly left of the Feign Death button (HUN-15). The equipped ammo's icon (taken from the equipped slot) is at the top and the total count is under it, coloured normal, yellow at the low level and red at the critical level or when none is left (HUN-02). With no ammo the count reads 0 and the icon is a grey question mark. It updates on the same events as the ammo alert. It is shown only for a Hunter with a ranged weapon.
- **HUN-12** Range indicator: how far the current target is, in bands that change as the player moves closer or further away. It is no longer drawn in the player area. The measurement runs on a plain frame about ten times a second and its result (`Hunter.bandNow`) is shown by the nameplate bar (HUN-19). The check is skipped while the nameplate bar is off. It has nine blocks from near to far: melee (M), dead zone (D), 10, 15, 20, 25, 30 and 35 yards, and the edge of shooting range (Max). The block the target is in is lit and past Max every block is dim. With no attackable target it is dim. The yard bands come from `C_Item.IsItemInRange` with items of known use range. Raptor Strike counts as melee only when Auto Shot is out of range, because Raptor Strike reports "in range" at every distance on this client. The dead zone is shown when the target is inside about 20 yards and Auto Shot refuses to fire. It checks at most 10 times a second (INV-05). The bands and the look are expected to change.
- **HUN-13** Range probe: `/ggg hunter range` prints every range measurement the client offers for the current target, so the human can stand at different distances and report which measurements change. It lists the interact distance checks, the item range ladder, Raptor Strike and Auto Shot by spell ID, the range of several hunter spells with their minimum and maximum range from the spell data, and the unit distance call if the client has it.
- **HUN-14** The widgets are placed by the Hunter module inside the Cluster container, in the free space under the player frame (CLU-18). If Cluster is off or not built, the widgets are not shown.

- **HUN-15** Hunter button area: under the essential cooldowns row (HUN-18) in the player area, three rows of 22 px secure spell buttons, each growing from the left. Row one is the aspects (Hawk, Monkey, Cheetah, Pack, Wild, Beast, Viper, Wolf, Dragonhawk), row two is the tracking spells (Track Beasts, Humanoids, Hidden, Elementals, Undead, Demons, Giants, Dragonkin) and row three is the traps (Freezing Trap, Immolation Trap, Frost Trap, Explosive Trap, Snake Trap). Only spells the character knows are shown, and a spell the client does not have is skipped. Clicking works in combat, and showing or hiding a button happens out of combat only (INV-01). Each button shows the cooldown and the game's tooltip. The aspect that is on and the tracking that is on are tinted green. Traps have no tint. A tall Feign Death button, 46 px wide and as high as the three rows, sits at the right of them and the ammo block (HUN-11) sits left of it, so each row is 154 px wide and holds six buttons. Feign Death is tinted green while the player is feigning. `/ggg hunter buttons` lists which spell names the game found and which it did not.
- **HUN-16** Pet buttons: in the pet area under the pet bar, a row of 22 px buttons (Revive Pet, Dismiss Pet, Feed Pet, Tame Beast, Beast Lore) and a row of three wide buttons (Call Pet, Mend Pet, Beast Training) in fixed slots. Mend Pet is cast on the pet. The same rules as HUN-15 apply.

- **HUN-17** Shot timer: while Auto Shot is on (the game's start and stop auto-repeat events), a glow sweeps across the range bar from empty to full over one shot, and a spark marks its edge until the next shot is ready. Each Auto Shot that goes off (spell ID 75, on the player's successful cast event) restarts the sweep. The sweep length is the player's ranged speed handed straight to the bar, because the speed is a secret value (CLU-12), and when that fails it is the measured gap between the last two shots. The glow is drawn only on the nameplate bar (HUN-19). `Indicators.lua` keeps the state and shares it through `Hunter.ShotState()` and the list `Hunter.shotBars`.
- **HUN-18** Essential cooldowns row: the spells of the Cooldown Manager's Essential section, shown as one row of icons under the player cast bar (CLU-26), the full width of the player area and 30 px high. Icons are up to 30 px and shrink to 14 px to fit, with at most 10 shown. The list is read only through the game's `C_CooldownViewer` functions (the Essential category and each cooldown's info), so the spells picked in the Cooldown Manager's settings are the ones shown, and an invisible or unknown spell is skipped. Calling the viewer frame's own methods is not done, because that tainted the Tracked Buffs viewer (D-029). Each icon has a cooldown swipe set from the game's duration object and the game's spell tooltip on hover. The row is rebuilt on the Cooldown Manager and spell events and the swipes update on cooldown events. It is plain frames, so it works in combat. Blizzard's `EssentialCooldownViewer` is in the hide list under CLU-15. `/ggg hunter cooldowns` prints the list and the icons shown.
- **HUN-19** Nameplate bar: while the current target can be attacked and its nameplate is shown, a small range bar is shown on that nameplate, on Blizzard's own nameplates. It is about 98 px wide and 6 px high with no text. It hangs 2 px under the nameplate's cast bar (a hidden cast bar keeps its place, so the bar does not jump when a cast starts), and 16 px under the health bar when the nameplate has no cast bar. The block for the target's band (`Hunter.bandNow`, HUN-12) is lit and the shot timer glow (HUN-17) sweeps across it. No extra range checks are made. The bar is a child of the nameplate and addon code only reads the nameplate's fields and never writes to them (INV-02). A nameplate the game marks as forbidden is skipped. `/ggg hunter nameplate on|off` turns it on or off, and it is on by default.
**Saved data** (`ns.db.modules.Hunter`):

```text
{ enabled = true,
  ammo = { warn = 200, critical = 50 },
  pet = { alerts = true },
  deadzone = { enabled = true, point = { "CENTER", "UIParent", "CENTER", 0, 160 } },
  nameplate = { enabled = true } }
```

**Known limitations.** Pet training points use `GetPetTrainingPoints`, which may not exist on this client. When it is missing, that alert and that line of `/ggg hunter pet` are skipped. Check it in the game.

---

## 7.3 Module: Camp

The third module. It puts the camping and resting items in one row of buttons under the player area of the Cluster. It is for every class.

- **CMP-01** The module is registered as `Camp` with no `classes` field, so it is for every class (MOD-06). Its frames use the `GGGUIManagerCamp` name prefix (INV-03).
- **CMP-02** The module places itself through `Cluster:OnBuilt` (CLU-18), in the Camp area of Cluster (CLU-25). If Cluster is off or not built, the buttons are not shown.
- **CMP-13** The buttons are in a grid two wide, numbered across and then down. The first five slots are the Hearthstone, the Cozy Sleeping Bag, the drink, the food and the toy (CMP-14), in that order. The campsite objects follow in the order of the list. A slot with no item is left empty, so the fixed buttons always keep the same place. The grid holds 12 buttons, so at most 7 campsite objects show.
- **CMP-14** Toy button: shown while the player has the toy (`PlayerHasToy`), which is the "Pouch of Violet Dust" with item ID 289439. The ID was taken from the item's use during the human's play and is not confirmed against the game, so `/ggg camp` prints the game's own name for the ID. A toy is used from the toy box and not from the bags, so the button is a secure button of the `toy` type with that ID. The button is refreshed on the toy events. The same combat rules as CMP-10 apply.
- **CMP-03** Every button is a secure item button (`type = "item"`, `item = <name>`, clicked on key up as in D-018), so clicking works in combat without addon code. A button shows the item's icon, its stack count and its cooldown, and the game's tooltip on hover.
- **CMP-04** Hearthstone button: shown while a Hearthstone is in the bags. It uses the Hearthstone by name, so a different stone that replaces it still works if the name is added to the list in the file.
- **CMP-05** Sleeping bag button: shown while the Cozy Sleeping Bag is in the bags.
- **CMP-06** Campsite area: one button for each campfire and campsite object found in the bags, placed after the five fixed buttons, in the same grid, across and then down. The names come from a list at the top of the file: the Basic, Journeyman and Expert Campfires and the objects of each profession (Mana Well, Fermenter, Sharpening Wheel, Anvil, Fish Bowl, Camp Tent and the others from the camping guides). The list is edited when the human finds a name that is wrong or missing. Placing one is an item use that opens a ground targeting reticle (confirmed by the human), so the buttons use the item. An item counts when its ID is known, or its name is exactly an object's name, or its name is an object's name followed by "Kit" (for example "Journeyman Campfire Kit"), or the spell it casts is in the list. Item IDs seen in the game are in `docs/IDS.md`.
- **CMP-07** Food button: shown while the bags hold food. It uses the food with the highest required level. When several have the same level, the larger stack wins, so the stack that runs out last is used first.
- **CMP-08** Drink button: the same for drink.
- **CMP-09** Food and drink are items of the Food and Drink class. They are told apart by the words in the tooltip, "eating" for food and "drinking" for drink (confirmed in the game for food). Items that say both count as food, and a readable tooltip with neither word is left out, for example a transformation treat. If no tooltip text is readable, the spell the item casts ("Food" or "Drink") decides, and then whole words in the item's name. Required level comes from the item data. A value the game hides or does not return counts as level 0 and is never compared as a secret value (CLU-12).
- **CMP-10** Showing, hiding and changing what a button uses is a protected change, so it happens out of combat only (INV-01, CLU-13). It is queued after combat when the bags change during a fight. The grid is rebuilt on `BAG_UPDATE_DELAYED`, `PLAYER_ENTERING_WORLD` and `PLAYER_REGEN_ENABLED`. The grid is empty, not an error, when the bags hold none of the items.
- **CMP-11** `/ggg camp scan` prints, for every item in the bags that the module would show or that looks like food, drink or a campsite item: its name, ID, class and subclass, required level, and the spell it casts. `/ggg camp` with no argument prints the same summary line by line for the buttons now shown. This is the probe the human uses to correct the name lists and to confirm the food and drink split.
- **CMP-12** The name lists are plain tables in the Camp files, so adding a name is a one-line change.

**Saved data** (`ns.db.modules.Camp`): `{ enabled = true }` for now. Settings are added when a part needs them (DAT-04).

**Changes in 0.20.** CMP-02 is replaced: the module no longer hooks the Cluster. It makes its buttons inside a holder in the Inventory window's scroll child, in an area called Camp at the top of the tab (D-055). `Camp:Attach(parent)` makes the buttons, `Camp:SetLayout(size, columns)` sets the button size and the row length, and the shown buttons are packed with no gaps. Everything else (the item lists, the secure buttons, CMP-10) is unchanged.

**Known limitations.** The campfire and campsite item names come from the beta camping guides, which disagree in places, and no item IDs are known yet. The module matches by name until the scan shows the IDs. Whether the Cozy Sleeping Bag and the campsite objects are items the bags can hold, or something else, is unconfirmed. Food and drink classification by use effect is unconfirmed on this client.

---

## 7.4 Module: Startup

The fourth module. It runs when the player logs in or reloads and, later, will configure things to the player's liking. This version only prints a message.

- **STA-01** The module is registered as `Startup` with no `classes` field, so it is for every class (MOD-06). It is registered after the other modules, so it sees their state.
- **STA-02** A moment after login, the module prints a short message in the normal chat window, in the addon's prefix colour. Line one has the addon version and points to `/ggg help`. Line two lists every registered module with its state, for example `Cluster on, Hunter on, Camp on, Startup on`. A module that is turned off shows `off`, and a module that is not for this class shows `not for this class`.
- **STA-03** The message is printed once for each login and each reload, and does not print again while the player zones.
- **STA-04** `/ggg startup` prints the message again. `/ggg startup on` and `/ggg startup off` turn the login message on and off (the module's `enabled` setting, DAT-04). With the module off, nothing prints at login but `/ggg startup` still works.
- **STA-05** Applying the player's preferred settings at login is not part of this version. It is added later when the human lists the settings.

**Saved data** (`ns.db.modules.Startup`): `{ enabled = true }`.

**Known limitations.** The message may scroll away under messages from other addons that load later. The delay is a default in the file and is adjusted after the human sees it.

---

## 7.5 Module: Bags

The fifth module. It is the BagBuddy addon turned into a module and kept essentially the same: one combined bag window in place of Blizzard's bags, with a bag filter window, items pinned to fixed backpack slots, a sell list and automatic junk selling. It is for every class. The code is in `Modules/Bags/`: `Bags.lua` (module, settings, junk selling, commands), `Window.lua` (the bag window), `Filters.lua`, `Pinned.lua`, `SellList.lua`, `NewItems.lua` and `Bank.lua` (the remembered bank, BAG-11).

- **BAG-01** The module is registered as `Bags` with no `classes` field (MOD-06). Its frames use the `GGGUIManagerBags` name prefix (INV-03). `Init` reads the settings and `Enable` builds the window, takes over the bag keys and registers the events. Showing and hiding the window in combat follows BAG-05.
- **BAG-02** The window is one combined grid of every bag the player has, 10 columns of 37 px slots with 5 px gaps (the sizes Blizzard uses), filled from the bottom right. It has a title, a search box that dims slots whose item name does not contain the text, a Sort button, a Filters button, a Pinned button, a Sell list button, the free slot count (green, yellow at 15 or fewer, red at 5 or fewer) and the player's money. It can be moved by dragging, and the position is saved. `/ggg bags reset` puts it back in the default spot. Escape closes it.
- **BAG-03** Each slot is a secure item button, so right-click uses the item and a click while a spell waits for a target (Disenchant and the like) hands the item to the spell, both in combat. Shift, Ctrl and Alt clicks go through Blizzard's own click handling. Ctrl + Alt + left-click marks or unmarks the item for sale (BAG-08). New items glow blue until the player hovers over them, quest items glow green, items on the sell list show a small coin, and hovering a bag on the bag bar lights up that bag's slots. The new item memory is kept for each character and survives a reload (`NewItems.lua`).
- **BAG-04** Settings are the module's saved data. The settings of the BagBuddy addon can be merged in once, in a session where the BagBuddy addon is loaded, because the game loads `BagBuddyDB` only for that addon (it was wrong to list it in this addon's `.toc`, D-037 correction). The merge adds the sell list items, pinned items and hidden bags it does not already have and fills in per-character records that are missing. It keeps the module's own auto-sell choice and window position, never changes `BagBuddyDB`, and records `imported = true`. The module then stays off for that session (BAG-10).
- **BAG-05** The window holds protected item buttons. A request to open or close it in combat is remembered and carried out when combat ends, except that the bag keys go through a hidden secure button whose click shows or hides the window, so they work in combat too. The buttons are laid out and kept up to date while the window is closed, so it can open in combat. Key bindings are updated after combat when they change in combat.
- **BAG-06** The module replaces Blizzard's global functions that open and close bags (`ToggleAllBags`, `ToggleBackpack`, `ToggleBag`, `OpenAllBags`, `OpenBackpack`, `OpenBag`, `CloseAllBags`, `CloseBackpack`, `CloseBag`) and hides Blizzard's bag frames. This is an exception to INV-02, kept as BagBuddy did it and recorded in D-037. It is a known risk of taint and is to be revisited.
- **BAG-07** Bag filters (Filters.lua) are the game's own bag filters for each bag (equipment, consumables, trade goods, junk, quest items, reagents), with two extra switches, "Skip when sorting" and "Don't sell junk", and one of the module's own, "Hide from view", which keeps a bag out of the combined window. The Sort button sorts the bags and then waits three seconds before pinned items are put back.
- **BAG-08** Selling: at a vendor the module sells every grey item with a vendor value and every item on the sell list, in bags that are not marked "Don't sell junk". Auto-selling junk is a setting (`/ggg bags sell`). The sell list is edited by Ctrl + Alt + left-click on an item, by dropping an item on the Sell list window, or with `/ggg bags mark`. A pinned item cannot be put on the sell list. Pinned items (`Pinned.lua`) are kept in backpack slots 1, 2, 3 and on in the order the player chooses. The module moves one item toward its place whenever the bags change, out of combat, and stops after 40 moves in a row.
- **BAG-09** `/ggg bags` with no argument opens or closes the window. Sub-commands are `filters`, `pinned`, `pin [item]`, `selllist`, `selllist print`, `mark [item]`, `bank`, `bank probe`, `junk`, `sell`, `reset` and `help`. `/bb` and `/bagbuddy` do the same as `/ggg bags`. They are registered only when the BagBuddy addon is not running.
- **BAG-10** If the BagBuddy addon is loaded, the module first merges its settings (BAG-04), then prints one message and stays off, because both replace the same bag functions and keys. Turning the module off with the manager needs a `/reload` to bring Blizzard's bags back (MOD-03).
- **BAG-11** Bank memory (`Bank.lua`): each time the bank is open the module reads it and saves it for that character, so it can be looked at later. It starts at `BANKFRAME_OPENED`, reads again half a second later and whenever `BAG_UPDATE_DELAYED`, `PLAYERBANKSLOTS_CHANGED` or `PLAYERBANKBAGSLOTS_CHANGED` fire while the bank is open, and stops at `BANKFRAME_CLOSED`. It reads the bags whose IDs come after the player's own bags (twelve IDs are looked at), and saves for each one its size and, for each slot with an item, the link, count, icon and quality. Bag ID -1 is the 32-slot keyring on this client, which is always with the player, so it is not part of the bank. A read that finds no bag with slots changes nothing, so a bank that has not loaded yet cannot wipe the memory. The bank bags of this client were found with `bank probe` (D-038).
- **BAG-12** The Bank button at the top left of the combined bag window opens the remembered bank, a read only window beside the bag window made of plain frames, so it opens in combat and away from the bank. It is 8 columns wide like the game's bank window and shows 10 rows, with the slots of all remembered bags in one flow, scrolling with the mouse wheel. It has a search box that dims items whose name does not contain the text, a quality coloured border, the count, the game's item tooltip on hover and Shift-click linking of the item. The footer shows the free slots and when the bank was last seen, or says the bank has never been seen. It can be moved, and Escape closes it. It cannot move, use or sell anything.
- **BAG-13** `/ggg bags bank` opens or closes the remembered bank. `/ggg bags bank probe` prints every bag ID from -2 to 25 outside the player's own bags that has slots, with the free count and how many slots return item information, and what is remembered.
- **BAG-14** The bag window is protected, so it is not listed in `UISpecialFrames` (INV-12). A plain frame named `GGGUIManagerBagsEscape` is listed instead. It is shown while the bag window is shown, and when the game hides it the bag window is hidden too, out of combat only. In combat Escape passes on to the game menu and the close button still works (D-040).
- **BAG-15** The combined bag window is closed by default, and the Inventory tab has a Combined bags button that opens it (setting `hideCombined` in the Inventory module, D-057). The module's secure toggler button gets a replacement `_onclick` snippet, set out of combat, that honours the attribute `ggg-suppress`, and a `PostClick` hook opens or closes the Inventory tab, so the bag keys work for both.

**Saved data** (`ns.db.modules.Bags`): `{ enabled = true, imported = false, autoSell = true, hiddenBags = {}, pinned = {}, sellList = {}, chars = {}, bagPoint = { "BOTTOMRIGHT", "UIParent", "BOTTOMRIGHT", -90, 100 } }`. A character's record in `chars` also holds `bank = { time, bags }` (BAG-11).

**Known limitations.** The replaced bag functions can taint Blizzard code (BAG-06). The item button handling depends on Blizzard's `ContainerFrameItemButtonTemplate` and its click handler, which can differ between client builds. No part of the module has been checked against the SDD tests yet beyond the human's use of the old addon.

## 7.6 Module: Layers

The sixth module, and for now a probe. WoW Forever moves players between layers (the client calls them shards) and shows a notice about five minutes before a forced change. The human wants the warning to be more obvious. No event, frame or call for it is documented, so this version only watches and records what the game does around the warning. A module that makes the warning obvious comes after the probe has shown what is available (D-033).

- **LAY-01** The module is registered as `Layers` with no `classes` field (MOD-06). It is off for watching until `/ggg layers probe on`, and then it watches at every login.
- **LAY-02** The probe reads and never writes to Blizzard frames (INV-02, D-029). It registers for all game events and logs each event with its text. For the first 20 seconds it only learns which events are everyday noise and mutes any seen four or more times. Later an event seen more than 30 times in a window of 10 seconds is muted, and a list of noisy name prefixes is skipped. Events and text that hold the words refresh, layer, phase or shard (the word "player" is removed before matching) always show and are always kept.
- **LAY-03** Once a second the probe scans Blizzard's frames for ones that became visible and logs their names, parents and texts, with a cap on lines per frame. A frame whose name matches the keywords is watched and its text changes are logged, up to 20 lines, to catch a countdown.
- **LAY-04** The probe hooks, after the fact, the start function, show and hide of the game's warning frame `ShardTransferImminentFrame` and its minimize button (`hooksecurefunc` and `HookScript` only). The frame, its texts (`SHARD_TRANSFER_COUNTDOWN_MESSAGE` and related strings) and the event `SHARD_TRANSFER`, which fires after a layer change, were found with this probe. What starts the five minute warning, and whether its countdown can be read, are not known yet.
- **LAY-05** The log keeps the last 500 lines and a second list of the 300 most important lines (keyword matches and notes), saved with the character, so busy chat cannot push the warning out. Commands: `/ggg layers probe on|off`, `note [text]` (a marker in the log), `log [n|keep|<word>]`, `clear`, `find [word]` (search the game's global names and `C_` APIs for layer words) and `inspect` (describe the warning frame).
- **LAY-06** `C_PlayerInteractionManager.ShardTransferConfirm` is called only by `/ggg layers swap` (LAY-07), only because the player typed it, only out of combat, and only while the game's layer warning is showing. It never runs on its own (D-065). Called with no warning showing it did nothing, which was measured on 2026-12-02 (D-064).
- **LAY-07** (not working when tried on 2026-12-03, see D-068) `/ggg layers swap` changes layer now. While the game's warning is showing it presses Refresh Now. Otherwise it runs the slash handler of the LayerSwap addon, the same as `/ls swap`, and says so if that addon is not loaded. It reads the layer from the server part of the ID of the first creature it can read (the target, the mouseover, the focus, then the nameplates) before the call, watches every 5 seconds for a minute and says whether the layer changed and whether the game's `SHARD_TRANSFER` event fired. The part of the ID after the server part is private to each creature since game build 71037 and is not used. Every result is written to the layers log.

**Saved data** (`ns.db.modules.Layers`): `{ enabled = true, armed = false, log = {}, keep = {} }`.

**Known limitations.** The probe has not yet seen a real five minute warning, so the module that shows a banner, a sound and a countdown is not designed. Behaviour in combat is unknown.

## 7.7 Module: Party

The seventh module. It shows the party members as round portraits on a curved arc, shaped like a bowl, just above the target of target and focus frames of the Cluster, so the most useful information sits close to where the eyes are. It is for every class. The code is in `Modules/Party/`: `Party.lua` (module, layout, commands) and `Member.lua` (one member).

- **PTY-01** The module is registered as `Party` with no `classes` field (MOD-06). Its frames use the `GGGUIManagerParty` name prefix (INV-03). It places itself through `Cluster:OnBuilt` (CLU-18) and asks Cluster to hide the game's `PartyFrame` with the other default frames (`Cluster:ReplaceDefaultFrame`, CLU-15, CLU-10).
- **PTY-02** The arc holds party members 1 to 4 from left to right. The player is not on it, and raids are not covered. The bowl opens upward, with its lowest part over the target of target and focus frames and the two outer members higher on each side. Each member is 60 px across. The arc has a radius of 170 px and the members sit at -60, -21, 21 and 60 degrees from straight down. The name takes 14 px under each member and the arc stands 6 px above the target strip. These numbers are defaults at the top of `Party.lua` and are adjusted after seeing them in the game.
- **PTY-03** A member is a secure unit button, so left-click targets and right-click opens the unit menu in combat (INV-01, INV-02). A secure unit watch shows it only while its unit exists, also in combat. It shows a round portrait, a health ring around it, a thinner power ring inside the health ring, the name under it, the level in a corner, up to three harmful effect icons above it, a white glow when the member is the current target, and a coloured glow when a harmful effect can be dispelled. The portrait is greyed while the member is offline or dead. The health ring is in the member's class colour.
- **PTY-04** The rings are ordinary status bars that fill from the bottom, cut to a ring shape with a mask texture, and the portrait is cut to a disc. The two images are `Textures/Disc.tga` and `Textures/Ring.tga`, 128 by 128 pixels, white with a soft alpha edge. The ring is 8 percent of its size thick. A mask texture is a game feature that clips a texture to the shape of another image.
- **PTY-05** Health, power and effect details may be hidden "secret" values (CLU-12). They are passed straight to the bars and icons, and every other read is guarded and skipped when hidden.
- **PTY-06** `/ggg party preview` shows four sample members to see the layout when not in a group. It cannot change in combat. `/ggg party` prints the state.

**Saved data** (`ns.db.modules.Party`): `{ enabled = true }`.

**Known limitations.** Not yet tried with a real group or in combat. The layout numbers are first guesses. Raid groups and the player are not shown.

---

## 7.8 Module: FriendOrFoe

The eighth module. It is the personal addon FriendBook, renamed GGG's FriendOrFoe and reworked to sit in the game's own Friends window. It has two sides. The friends side remembers every character each Battle.net friend has been seen playing, so a friend can be mailed while offline. The foes side keeps a list of players the human dislikes, with a reason for each, and warns when one of them is near or does something. It is for every class. The same files also make a standalone addon for other people (FOE-01).

- **FOE-01** There are two forms built from the same seven shared files (`Friends.lua`, `SideWindow.lua`, `Window.lua`, `Foes.lua`, `Dislikes.lua`, `Notices.lua` and `Alerts.lua`). The standalone addon is `GGG's FriendOrFoe` in the repository `ggg-friendorfoe` (folder `GGGFriendOrFoe`, saved variable `GGGFriendOrFoeDB`, commands `/foe` and `/friendorfoe`). The module is `Modules/FriendOrFoe/` here. Each form has a small entry file that creates the shared table, gives it a prefix, the command text and the table to save data in, and starts it: `Main.lua` for the addon and `Module.lua` for the module. The shared files use only that table, never `ns.db`, so they cannot clash with the manager's namespace. A script in the other repository copies the shared files into `Modules/FriendOrFoe/` and marks the copies as generated (STR-09, D-042). The module registers `FriendOrFoe`, the command `/ggg foe`, and the short commands `/foe`, `/friendorfoe`, `/fb` and `/friendbook`. Its frames use the `GGGFriendOrFoe` prefix (INV-03).
- **FOE-02** Two copies would add two right-click entries and two sets of alerts, so each form stays off with one message when the old FriendBook addon is loaded, and the module also stays off when the standalone addon is loaded.
- **FOE-03** Old data: the friends, the dislikes and the first-read flag of FriendBook are merged in once, in a session where the FriendBook addon is loaded, and then `importedFromFriendBook = true` is recorded. The game loads a saved variable only for the addon that owns it, so listing `FriendBookDB` in this addon's `.toc` does not work (D-042 correction). The merge keeps anything already saved and never changes `FriendBookDB`. Each form attaches its data first and then stays off if FriendBook is loaded.
- **FOE-04** Friends: on `PLAYER_ENTERING_WORLD`, `BN_CONNECTED` and the Battle.net friend events, the friend list is read once after a short delay. For each friend online in this version of the game, the character is saved under the friend's BattleTag with its name, realm (without spaces or hyphens, as the mail box wants it), class, level, faction and the time it was seen. The first read is quiet. `/foe scan` reads it now.
- **FOE-05** The friends side lives in the game's Social UI window, `SocialUIFrame` on this client (the older `FriendsFrame` is the fallback). Our own frames are children of it and nothing of the game's code is changed (INV-02). A small Alts button is added to every Battle.net friend row that has a saved character, through the friends list scroll box's `OnInitializedFrame` callback, which the game offers to addons. Clicking it opens the Alts window beside the Friends window, in the style of the game's Ignore List window (the same framed window, scroll list and bar, size 320 by 292, at the Ignore List's place), with only that friend's character names, one row for each name (the most recently seen record), class coloured. Hovering a name shows the BattleTag, level, class and when it was seen. Clicking it fills the mail "To:" box when the mail window is open, and Shift plus right-click forgets it. `/foe` opens the Friends window with everyone's alts in the same window.
- **FOE-06** The foes side: a Foes entry is added to the Friends window's menu with `Menu.ModifyMenu("MENU_SOCIAL_UI_BATTLE_NET_BAR")` (the older tag `CONTACTS_MENU` is also tried). It opens a Foes window made like the Ignore List window, with the foe's name in gold and the reason beside it, a click to select, a double-click to change the reason, an Add Foe button that starts from the target and a Remove from list button. The Foes, Alts and Ignore List windows close each other, because they share one place. Our windows close the Ignore List through the Social UI's own `HideActiveSideWindow` (in a guarded call), so its record of the open side window stays right, and the Ignore List closing ours is a plain post-hook (D-044).
- **FOE-07** Adding a foe: an entry, "FriendOrFoe: add to dislikes" or "edit dislike reason", is added to every player-style menu in the game's `UnitPopupMenus` table (those whose names look player related, leaving out Battle.net, pet, self, Discord and recruit-a-friend menus). It works on a name clicked in chat, where there is no unit and the name can be "Name-Realm": the realm is split off, and the class and realm come from the sender of that chat line. `/foe dislike <name>` adds a name (Shift-clicking a name in chat fills it in) and `/foe dislike` alone uses the target. A small window takes the reason.
- **FOE-08** Alerts: the module finds out when a foe is seen nearby (a nameplate, mouseover or target), speaks in /say or /yell, joins the guild (the game's own join message), joins a channel, whispers, or joins the party or raid. Each of these is a switch in `alerts` (all on by default) and `/foe alerts` lists them. Names and details can be hidden values, so every read is guarded. The combat log is protected on this client and is not used. After combat everything in view is looked at again. "Near" means a nameplate is showing, since the game gives no map position for other players.
- **FOE-09** An alert is a red bar near the top of the screen with the foe's name, level and class, what they did and the reason, with a sound (the raid warning sound through the Master channel). There are up to three bars of 330 by 54 px that stay 30 seconds, and a foe stays quiet for 90 seconds after a bar is dismissed or runs out. Clicking a bar for a foe who is close (seen, say, yell) targets them with a secure macro `/targetexact <name>`, because the game needs a real click for that. Right-click or the x dismisses a bar, and Shift plus drag moves all the bars.
- **FOE-10** Secure-frame rules for the bars: the click button is a protected child of its bar, anchored to the screen and never to the bar (INV-01), so the bar can show and hide in combat. The macro is written only out of combat. An alert that needs the macro and arrives in combat is queued, with a sound and a chat line, and the bar appears when combat ends after a fresh look at what is in view (D-045).
- **FOE-11** The windows follow INV-13 (their close buttons hide them directly), and the dislike list's reason window is a plain framed window.

**Saved data** (module: `ns.db.modules.FriendOrFoe`, addon: `GGGFriendOrFoeDB`): `{ friends = { [battleTag] = { lastSeen, chars = { ["Name-Realm"] = { name, realm, class, level, faction, lastSeen } } } }, dislikes = { ["Name-Realm"] = { name, realm, reason, class, level, added } }, started = false, importedFromFriendBook = false, alerts = {}, noticePoint = nil }`. The module's table also holds `enabled`.

**Known limitations.** The guild and channel join alerts, the targeting click and the standalone addon have not been tried in the game. The names the Friends window's row code gives the button are taken from the game's source and may differ on the client. A character saved under two realm names shows once by name.

---

## 7.9 Module: Track

The ninth module. It keeps a list of monsters and players the human wants to know about. Names are typed into a window, or taken from quests, and the module watches for them the way FriendOrFoe watches for foes. It is for every class. The code is in `Modules/Track/`: `Track.lua` (module, list, commands), `Quests.lua`, `Bars.lua`, `Scanner.lua` and `Window.lua`.

- **TRA-01** The module is registered as `Track` with no `classes` field (MOD-06). Its frames use the `GGGUIManagerTrack` name prefix (INV-03). It has its own alert bars and does not depend on FriendOrFoe (D-046).
- **TRA-02** `/ggg track` opens or closes the tracking window, made like the game's other windows. A box takes the name of a monster or player, and Enter or the Add button adds it. Add target adds the name of the current target. The list scrolls, and each row shows the name and when and where it was last seen, with a tooltip. Clicking a row selects it and Remove takes it off. The title shows the count. The window can be moved, remembers its place, closes with Escape and follows INV-13.
- **TRA-03** A name typed on its own matches that name on any realm. A name typed as `Name-Realm` matches only that realm. Names are kept in lower case as the key and the typed spelling is shown.
- **TRA-04** The scanner watches nameplates, the mouseover and the target by name, and a tracked monster speaking in `CHAT_MSG_MONSTER_SAY` or `CHAT_MSG_MONSTER_YELL`. A dead monster is ignored. Every read is guarded against hidden values, the combat log is not used, and after combat everything in view is looked at again, as in FOE-08. A player on another realm is targeted by `Name-Realm`.
- **TRA-05** A find raises a blue TRACK bar near the top of the screen, to the right of the foe bars, with a sound (the ready check sound where the client has it, otherwise the raid warning). The bar shows the name, level and class or creature type, where and when it was last seen (or "First sighting"), and a click to target it. The bars follow the same secure-frame rules as FOE-10 and the same timing as FOE-09.
- **TRA-06** Each list entry records `lastSeen`, `lastZone` and `seen`, the number of times it was found. Only a new sighting counts, not a refresh of the same bar or one still quiet after a dismissal.
- **TRA-07** Quests: the module reads the quest log with `C_QuestLog.GetNumQuestLogEntries`, `GetInfo` and `GetQuestObjectives` (the older quest log functions are the fallback). For each unfinished kill objective (type `monster`), it takes the monster's name from the objective text using the game's `QUEST_MONSTERS_KILLED` format. Only a monster the quest wants once is taken, because a quest that wants eight of a common monster would raise a bar for each one passed. `/ggg track quests all on` takes every kill objective. Such names are marked `source = "quest"` with the quest's title, are light blue in the window and show the quest on the bar. The list follows the quest log after `QUEST_LOG_UPDATE`, `QUEST_ACCEPTED`, `QUEST_REMOVED`, `QUEST_TURNED_IN` and entering the world: a quest name is taken off when its objective is done or the quest has left the log. Nothing is taken off while the log reads empty, which it does for a moment after login. A quest name removed by hand stays off for that quest until the From quests button is pressed. A name the human typed is never taken off by this. The setting `autoQuests` turns the automatic updates off.
- **TRA-08** Commands: `/ggg track` opens the window. `add <name>`, `remove <name>`, `list`, `test` (a sample bar), `sound on|off`, `alerts on|off`, `quests` (read the quest log now), `quests auto on|off` and `quests all on|off`.
- **TRA-09** The list in the window is split into areas by the `source` of each name, each under a header row that folds, and the folded state is saved in `collapsed`: monsters for quests (`quest`), rare beasts of the zone (`zone`), beasts with pet skills you lack (`petskill`) and other, which holds names the human typed or targeted. A name keeps its source when the same name is typed again, so Zoning can still take it off when the zone is left.
- **TRA-10** A quest objective that wants a monster is read in both wordings the client uses, the count first (`0/3 Mosh'Ogg Spellcrafter slain`) and the count last. The lower case action word after the name is dropped. The Zoning module hands over the IDs of the quests of the zone (`Track.Quests.include`, not saved), and every kill objective of those quests counts however many are needed. While that set is empty, a monster a quest still wants stays on the list, so it is not taken off and put back at login (D-059).
- **TRA-11** Clicking a name shows it in a viewing panel that takes the bottom third of the window (`Info.lua`, D-062). The left side is a 3D model, turned by dragging. The right side holds the name, level and kind and a block of details that scrolls. The details are the entry's own data (where it came from, when and where it was last seen, how many times), then, for rare beasts of the zone and for beasts added for pet skills, the Beastmaster data of the Pets module (family and role, skin, where it is found, attack speed, diet, abilities, damage modifier, NPC ID) and its credit. Other names use Questie's database through the global `LibQuestieDB` when Questie is loaded. When the name is the current target, its real level, type, family, health and reaction are added.
- **TRA-12** The model is made from the unit when the name is the target, and from the NPC ID of the Beastmaster row or of Questie's first entry for the name otherwise. With neither, the panel says no model was found.
- **TRA-13** Nothing is written to Questie's data, and the panel degrades without it. The panel is not protected and sits inside the tab, so it follows INV-14 only through the tab.

**Saved data** (`ns.db.modules.Track`): `{ enabled = true, targets = { [lowerName] = { name, added, lastSeen, lastZone, seen, source, questID, questTitle, zone, skills } }, alerts = true, sound = true, duration = 30, autoQuests = true, questAll = false, questIgnored = {}, collapsed = {}, windowPoint = nil, barPoint = nil }`. `source` is `quest`, `zone`, `petskill` or absent for a name the human added.

**Known limitations.** Not yet tried in the game. How the client words kill objectives is unconfirmed, so reading the monster's name from the text may need adjusting. A tracked name that is a common monster raises a bar for every nameplate until it is dismissed.

---

## 7.10 Settings window and minimap button

The manager's own settings window and its minimap button. They are not a module, so they cannot be switched off, and they live in `Config/` (STR-08).

- **CFG-01** `Config/Config.lua` is the window, `Config/Panels.lua` defines its sections and `Config/Minimap.lua` is the button. `/ggg config` opens or closes the window and `/ggg config <section>` opens that section. A section is added with `ns.Config:AddPanel(id, title, build)`, where `build(view)` puts controls in the section's view. A section looks up its module when first opened, so load order does not matter.
- **CFG-02** The window is the game's framed window with a list of sections down the left and the chosen section's controls on the right. The sections are General (every module on or off, and the minimap button switch), Cluster, Hunter, Camp, Party, Bags, Friends and foes, Zoning, Quest objectives, Inventory, Hunter pets, Chat, Drawers, Track, Layers, and About and commands. The controls are a header, a note, a checkbox, a number box and a button. Sliders and drop-down menus are not used, so the window needs only the check button, edit box and push button templates, and the checkbox is made from the game's check box images.
- **CFG-03** A setting that a module reads while it runs is changed directly, for example the pet alerts, the ammo counts, and the Track and foe alert switches. Where a module already has a command that applies a change properly, the control runs that command, for example the Cluster layout boxes, the dead zone, the nameplate bar and the layer probe, so each module stays the one place that knows how to apply its own setting. A setting that only applies when the game starts (a module on or off, hiding the game's frames) shows "Some changes need a reload" with a Reload UI button.
- **CFG-04** The window is not protected, so it closes with Escape and in combat (INV-12, INV-13). It remembers its place and the last section.
- **CFG-05** The minimap button is built the way the LibDBIcon library builds its buttons: 31 px, the same dark disc, icon and round border, parented to `Minimap` and named `LibDBIcon10_GGGUIManager`. Addons that gather minimap buttons into a tray look for that name. OneForAll's "Collect minimap buttons" gathers any child of the minimap whose name starts with `LibDBIcon10_`, whatever its size, so it picks the button up with no change on the manager's side. Left-click opens the settings window. It can be dragged around the minimap and its angle is saved. A switch in General hides it. It is the one frame whose name does not use the `GGGUIManager` prefix by design (INV-03).

**Saved data** (`ns.db.config`): see section 6.

**Known limitations.** Not yet tried in the game. The sections are written in one file, so a new module's section is added there. Letting each module declare its own options (section 13) would remove that.

## 7.11 Module: Drawers

The tenth module. A panel on the left edge of the screen and one on the right, each holding a set of tabs. The tab buttons sit at the screen edge all the time. Clicking a tab slides its drawer out with that tab's window in it, clicking it again slides it back, and clicking another tab of the same drawer swaps what it shows. Other modules add a tab with `ns.Drawers:Register{ id, title, icon, side, build, dock }`. The code is in `Modules/Drawers/Drawers.lua`.

- **DRW-01** The module is registered as `Drawers` with no `classes` field (MOD-06). A drawer is a plain frame that holds the tab buttons and the open tab's window as children, and sliding moves them together (D-049). Nothing of the game's own frames is moved into it.
- **DRW-02** Every drawer runs the full height of the screen and is 380 px wide, so a tab's window is given the whole drawer and lays itself out to fit it. A window does not set its own size or position. The drawers use the fullscreen frame strata, so nothing else shows through them. The tab buttons are 34 px, in a column on the drawer's inner edge starting 240 px below the top of the screen, clear of the minimap and the buffs. A tab's window must not be a protected frame.
- **DRW-03** A tab registers with an id, a title for its tooltip, an icon, the side it starts on, a `build` function that returns its window the first time it opens, and an optional `dock` function called once with that window so the module can drop its own dragging and close button. The player can move a tab to the other drawer with `/ggg drawers move <id> left|right`. Which tab is open and whether the drawer is open are saved per side.
- **DRW-04** A tab can show a short text in place of a count on its button, over the icon, with a colour (`Drawers:SetBadge(id, text, r, g, b)`). The Inventory tab uses it for the number of free slots (IVT-07).
- **DRW-05** A drawer, a slide, a pin and a move follow INV-14. In combat a request to open, close, toggle, pin or move a tab waits for the end of combat, unless the drawer may move in combat (DRW-09), and a slide pauses only while the drawer holder is protected.
- **DRW-06** Pinning (D-063). A small P beside a tab button, a right-click on the button and `/ggg drawers pin <id>` pin or unpin a tab. A pinned tab has a drawer of its own, always open, and the pinned drawers stack inwards from the screen edge in the order they were pinned, the first against the edge. The ordinary drawer and the tab buttons sit just inside the last pinned drawer. Clicking a pinned tab's button, or a hotkey that toggles it, does nothing, so a pinned tab stays open. Unpinning closes it. Pinning a tab that is open in the ordinary drawer closes the ordinary drawer. Moving a pinned tab to the other side unpins it. Pins are saved in `pins` and restored when the tab registers.
- **DRW-07** Removed on 2026-12-03. The minimap was moved in from the right edge for the right drawer (D-063), and it did not move in the game, so the code was taken out. The minimap stays where the game puts it, and the drawer covers it when it is open. A later version may try again.
- **DRW-09** `Drawers:OpenTab(id, noQueue)` opens a tab in combat when the drawer, the tab's window and the window it replaces are not protected (`IsProtected`). With `noQueue` it returns false and does nothing when they are, instead of waiting for the end of combat. A tab with secure buttons, such as the Objectives tab once it holds quest item buttons, and the right drawer while the Inventory tab is built, are protected (D-071).
- **DRW-08** Commands: `/ggg drawers` lists the tabs with their side, whether they are open and whether they are pinned. `left` and `right` open or close that drawer, `open <id>` opens or closes a tab, `move <id> left|right` and `pin <id>`.

**Saved data** (`ns.db.modules.Drawers`): `{ enabled = true, assign = {}, sides = { left = { active, open }, right = { active, open } }, pins = { left = {}, right = {} } }`.

**Known limitations.** Not yet tried in the game. A drawer tab cannot open in combat. Each pinned drawer takes a full 380 px, and the number of pins is not limited. The pin is a letter and not an icon.

---

## 7.12 Module: Chat

The eleventh module. Replacement chat panels in a tab of the left drawer. It does not reuse or reparent the game's chat frames. It registers the `CHAT_MSG_` events on its own frame, turns each into a line and writes it into its own scrolling message windows (D-050, D-061). The code is in `Modules/Chat/`: `Chat.lua` (module, groups, events, history, commands) and `Panel.lua` (the panels, the channels window and the copy window).

- **CHT-01** The module is registered as `Chat` with no `classes` field (MOD-06). Its frames use the `GGGUIManagerChat` name prefix (INV-03).
- **CHT-02** A message is sorted into a group, and a panel shows the groups ticked for it. The groups are say, yell, emotes, party, raid, instance and battleground, guild, officer, whispers, Battle.net whispers, general, trade, local defense, looking for group, other channels, monsters and bosses, loot, money, experience and honor and reputation and skills, system messages and game notices. A numbered channel is sorted by its base name. A message whose text the game marks secret cannot be shown and is counted.
- **CHT-03** There are five panels, in this order by default: Chat, Channels, Local (say, yell, emotes and monsters), Loot and system (loot, money, experience, system and game notices) and Whispers (whispers and Battle.net whispers). A kind of message can be in more than one panel. A panel's name and groups are changed in the Channels window, opened by the Channels button in its header. Battle.net names are light blue and are not links, because the game's player link would whisper the wrong person.
- **CHT-04** Game notices are the lines the game shows in the middle of the screen (`UI_INFO_MESSAGE`, yellow, and `UI_ERROR_MESSAGE`, red), such as quest accepted and quest log full. They are listened for apart from the chat events, and the group is added once to every saved panel that shows system messages. Every `print` from any addon is copied into the system group while the game's own windows are hidden, because it would otherwise go to a window nobody can see.
- **CHT-05** Each panel header has a minimize button that folds the panel to its header and shows the number of lines that came in while it was folded, up and down buttons that swap the panel with its neighbour (its size, name, groups and lines go with it), a Copy button and the Channels button. The boundary between two open panels is dragged to change their sizes and double-clicked to reset them. The heights are read once when a drag starts. The order, the sizes (`weights`) and the folded state are saved.
- **CHT-06** The Copy button opens a movable window with the panel's lines, taken from the history, as plain text with colours, links and icons removed, all selected and ready for Ctrl+C. The text can be edited and the edit is not kept.
- **CHT-07** The history keeps the last 400 lines so a panel can be drawn again after its groups change. The game's own chat windows are hidden by default. The chat box is made transparent and click-through and held that way by a post-hook, and it is re-anchored under the panels. Showing them again needs a reload.
- **CHT-08** Commands: `/ggg chat` opens or closes the tab, `edit <1 to 5>` opens a panel's channels, `stamps on|off`, `default hide|show` and `test`.

**Saved data** (`ns.db.modules.Chat`): `{ enabled = true, timestamps = false, hideDefault = true, panels = { { name, groups = { [id] = true }, minimized } }, weights = {} }`, with one-time flags for migrations that moved whispers into their own panel, swapped the Local and Loot and system panels and added the game notices group.

**Known limitations.** Not yet tried in the game. The format of the Battle.net whisper event arguments is a guess. The copy window copies the saved history and not what a panel's own window shows, so it can differ after a reload.

---

## 7.13 Module: Objectives

The twelfth module. The quest objectives tracker as a tab of the left drawer. It is a copy of the game's tracker and not the game's own frame moved, because the game's tracker holds protected quest item buttons (D-052). The game's tracker is hidden outside combat and made see-through in combat, with an `OnShow` hook and a `SetAlpha` post-hook. The code is in `Modules/Objectives/`: `Objectives.lua` (reading the log), `Window.lua` (the tab) and `ZoneQuests.lua` (the zone quests dialog).

- **OBJ-01** The module is registered as `Objectives` with no `classes` field (MOD-06). Its frames use the `GGGUIManagerObjectives` name prefix (INV-03). It needs the Drawers module, and without it the game's tracker stays.
- **OBJ-02** The list shows the tracked quests, or every quest in the log with a button that switches between the two. A quest is a title and its objectives, in the game's colours: the quest in gold and a finished quest in green, each objective in white and a finished objective in green. A click opens the quest in the quest log, Shift-click links it in chat and a right-click stops tracking it. It is redrawn once a moment after the quest events.
- **OBJ-03** A summary block under the title gives, for the whole quest log whatever the list shows: the quests carried and the limit with how many are free (red when none are free and yellow at three or fewer), how many are tracked and how many are ready to turn in, how many the log files under the zone and how many under other zones, and how many have a marker on the map. The limit comes from `C_QuestLog.GetMaxNumQuestsCanAccept` and falls back to 25.
- **OBJ-04** A Ready to turn in list sits under the summary. Each finished quest is a row with its name, the experience it is worth and the zone where it is turned in. The total experience is in the title bar. The zone is taken from the game's quest waypoint (`C_QuestLog.GetNextWaypoint`) and, failing that, from a marker on the map the player is on. When neither answers the row says location unknown. A click opens the quest. At most six rows show, with a count of the rest.
- **OBJ-05** A quest that gives an item to use gets a secure icon in a strip under the header, from `GetQuestLogSpecialItemInfo`, with its cooldown. Using an item is protected, so the strip is brought up to date out of combat only (INV-14).
- **OBJ-06** (not tested, see D-068) A quest row shows which party members also have the quest, from `C_QuestLog.IsUnitOnQuest` (the older global is the fallback): the name for one member, a count for more, with every name in the tooltip. A party of up to four is checked and a raid is not. The game only knows a member's log after that member's client has shared it.
- **OBJ-07** The Zone quests button, and `/ggg objectives zone`, open a dialog of every quest Questie lists for the zone the player is in, read from Questie's journey data and its own rules for what can be done. The quests are grouped as ready to turn in, in progress, available, completed and not available yet, with the last two folded by default and the folded state saved in `zoneCollapsed`. A row's tooltip gives the level, the state and who starts the quest. Without Questie, or while Questie is still building its list, the dialog says so.
- **OBJ-08** Commands: `/ggg objectives` opens or closes the tab, `all` and `tracked` choose the list, `zone` opens the zone quests dialog and `default hide|show` controls the game's tracker.

**Saved data** (`ns.db.modules.Objectives`): `{ enabled = true, hideDefault = true, showAll = false, zoneCollapsed = {} }`.

**Known limitations.** Not yet tried in the game, apart from the summary and the turn in list, which the human found good. The quest waypoint call returned nothing on the human's client, so the turn in zone reads location unknown until Questie's turn in data is used for it. The zone quests dialog depends on Questie's module names and is untested.

---

## 7.14 Module: Pets

The thirteenth module. A database of the hunter pets, in a tab of the right drawer. The data was read from Beastmaster (beastmaster.io/forever), a fan project, on 2026-11-30 (site version v1.39.599). It is copied data, generated into `Data.lua`, and always carries its credit (D-051). The code is in `Modules/Pets/`: `Data.lua`, `Pets.lua` (reading the rows, searching, the commands), `Skills.lua` (what the hunter knows) and `Window.lua`.

- **PET-01** The module is registered as `Pets` with no `classes` field (MOD-06). Its frames use the `GGGUIManagerPets` name prefix (INV-03). It is useful to hunters and is not limited to them.
- **PET-02** Each pet is one row of fields separated by a pipe: NPC ID, rarity (normal, rare or elite), name, level or level range, skin, where it is found, attack speed, diet as two letter codes, and the abilities it knows. Each family has its role, damage modifier, diet and its own ability. The rows are read into tables the first time they are needed.
- **PET-03** The window lists the families and the pets, with a search by name, zone, skin or ability and an option to show only pets that can be tamed at the hunter's level. The window, the settings window and `/ggg pets credits` all show the credit. WoW cannot open a browser, so the address is shown in a read-only box to copy with Ctrl+C.
- **PET-04** `Pets:RareNamesIn(zone)` gives the names of the rare pets found in a zone. A pet's zone can carry a note in brackets or a place before the zone, so both forms are matched. The Zoning module uses it.
- **PET-05** Skills (`Skills.lua`, D-066). The abilities a hunter has learned are read from the spell book, from the spell book of the pet that is out and from the Beast Training window each time it opens, and saved as the highest rank seen for each ability. Only abilities named in the data are kept, and the speed notes (faster attack, slower attack) are not abilities. `Pets:SkillBeastsIn(zone, level)` gives the beasts of the zone that can be tamed at that level and know an ability the hunter does not, or knows only at a lower rank, with up to two beasts for each missing ability, preferring beasts that teach several and then those nearest the level. Until something has been read it returns nothing and the reason, and never every beast.
- **PET-06** Commands: `/ggg pets` opens or closes the tab, `/ggg pets <text>` opens it with a search, `credits` prints the source and `skills` prints what was read, where from, and which beasts the current zone would add.

**Saved data** (`ns.db.modules.Pets`): `{ enabled = true, tameable = false, skills = { [lowerAbilityName] = rank }, skillsFrom = { [source] = date } }`, with the window's own settings.

**Known limitations.** Not yet tried in the game. The data stays as it was read and is updated only by reading the site again. It lists no terms for reuse, so it is for personal use, and the owner of the site is to be asked before the addon goes to others. Where the game keeps the pet skills a hunter has learned is unconfirmed, which is why the skills are read from three places.

---

## 7.15 Module: Zoning

The fourteenth module. A set of actions that run when the player moves into a new zone (D-053). An action is registered with `Zoning:RegisterAction{ id, label, description, default, available, run, undo }`, is switched on or off in the settings window, and runs once on a new zone with the zone, the zone before and the reason (`login`, `zone` or `manual`). The zone is read with `GetRealZoneText`. The code is in `Modules/Zoning/`: `Zoning.lua` (the registry and the commands) and `Actions.lua` (the actions).

- **ZON-01** The module is registered as `Zoning` with no `classes` field (MOD-06). It runs its actions at login, a moment after the world has loaded, and on every new zone. An action that needs another module says so with `available`, and the settings window shows the reason.
- **ZON-02** `trackRares`, on by default: the rare beasts that live in the zone, from the Pets data, are added to the Track list with the source `zone`, and the ones added for the zone before are taken off. A name already on the list, whatever its source, is left alone and is never taken off by this.
- **ZON-03** `trackQuests`, on by default: the quests of the zone are put on the game's quest tracker and the quests of other zones are taken off it. Nothing is abandoned. A quest is of the zone when the quest log files it under the zone, or when `C_QuestLog.GetQuestsOnMap` lists it for the map the player is on. The set of those quests is then given to the Track module so that every kill objective of them counts (TRA-10), and the action prints one line with the number of quests of the zone, of monsters wanted and of monsters added. At login it waits 6 seconds, and it tries again a few times while the quest log is still empty.
- **ZON-04** `trackPetSkills`, off by default and for hunters only: the beasts of the zone that can be tamed at the hunter's level and know a pet ability the hunter lacks are added to the Track list with the source `petskill`, the ones added for the zone before are taken off, and names the human typed, took from quests or got as rare beasts are never touched (PET-05, D-066). It says so and adds nothing until the hunter's pet skills have been read.
- **ZON-05** Commands: `/ggg zoning` shows the zone and which actions are on, `run` runs the actions for this zone now, `on|off <id>` switches an action and `quests` prints what the quest action sees and what it would do, with, for every quest in the log, each objective as the game gives it and the monster name read from it.

**Saved data** (`ns.db.modules.Zoning`): `{ enabled = true, actions = { [id] = true or false } }`. An action with no saved value uses its default.

**Known limitations.** Not yet tried in the game, apart from the quest monsters reaching the Track list, which the human's log showed. Taking quests off the game's tracker includes quests the human tracked by hand. How well the map marker call works on this client is not confirmed.

---

## 7.16 Module: Inventory

The fifteenth module. Everything the player carries, grouped into areas, in a tab of the right drawer. Where an item sits in the bags does not matter. Every item is one button, there are no empty slots, and each item lands in one area (D-054). It sits beside the Bags module and changes nothing in the bags, so the two can run together. The code is in `Modules/Inventory/`: `Inventory.lua` (reading the bags, the areas, the commands), `Tools.lua` (the tradeskill tool list) and `Window.lua`.

- **IVT-01** The module is registered as `Inventory` with no `classes` field (MOD-06). Its frames use the `GGGUIManagerInventory` name prefix (INV-03).
- **IVT-02** The areas, from the top down, are Camp (the Camp module's buttons, D-055), quest items, consumables, weapons and armor, ammo, tradeskill tools, trade goods, other, junk (grey items) and Bags (the bag slots themselves). An item goes to the first area it fits. Each area has a setting for whether it is shown, grid or list, the sort (by name for now), the icon size and whether it is folded.
- **IVT-03** Ammo and Bags are pinned in a strip along the bottom of the tab, Ammo above Bags, outside the scrolling list, and the list ends above the strip (D-067). The pinned areas have their own parent frames inside the strip because a scroll child clips its children.
- **IVT-04** Item buttons are secure buttons. A right-click uses the item with a `/use bag slot` macro, and the other clicks go to the game's own handler so pickup, splitting and links work. While a spell waits for a target, a left-click targets the item (D-058). The tab is not redrawn in combat and is drawn when combat ends (INV-14).
- **IVT-05** The Bags area holds a button for the backpack and for each bag slot, showing free slots. A bag is dropped on a slot to equip it and a click picks one up, using `PutItemInBag`, `PutItemInBackpack` and `PickupBagFromSlot`. The game's own bag bar is hidden, like the chat windows, with an `OnShow` hook (D-056). The game's buttons are not moved or reparented.
- **IVT-06** The tab opens and closes along with the bags, whether they are opened by a key, a vendor window or the Bags module's toggler (setting `openWithBags`). A row at the top shows the money carried in the usual coin colours. The Combined bags button opens the combined bag window, which is closed by default (BAG-15).
- **IVT-07** The tab's icon in the drawer shows the number of free slots over the bag icon (DRW-04). Quiver and ammo bags are not counted and a reagent bag is.
- **IVT-08** Tradeskill tools are listed by name and by pattern in `Tools.lua`, plus the item type for fishing poles. The names are written from memory of the game and are not checked against this client, so a missing tool is added to that file. `/ggg inventory tools` lists the tools found in the bags.
- **IVT-10** In combat the bag key shows the combined bag window instead of the tab, because the tab can't open then (INV-14). The secure snippet of the bag key button lets the click through when `PlayerInCombat()` is true, the tab does not queue behind it, and a window opened in combat is a normal window until it is closed, after which the key opens the tab again. A click on the tab's own button and other callers of the bag functions still wait for combat (D-070).
- **IVT-09** Commands: `/ggg inventory` opens or closes the tab, `area <id> show|hide|grid|list`, `tools`, `withbags on|off`, `combined hide|show` and `bagbar hide|show`.

**Saved data** (`ns.db.modules.Inventory`): `{ enabled = true, areas = { [id] = { shown, mode, sort, collapsed, iconSize, split } }, iconSize = 34, markEquipped = true, hideBagBar = true, openWithBags = true, hideCombined = true }`.

**Known limitations.** Not yet tried in the game, apart from the bag key opening the tab. The tab shows stale slots during a fight. Left-click targeting with a spell is only partly covered. Bags stays the one that sells junk, pins items and remembers the bank until Inventory does those too.

## 7.17 Module: Meters (the Battle Report)

The seventeenth module. The game's damage meter and a threat list in one tab of the left drawer, called Battle Report (D-069, D-071). The module and its command are named Meters. Files: `Meters.lua`, `Damage.lua`, `Threat.lua` and `Window.lua` in `Modules/Meters/`.

- **MET-01** The tab has the damage meter above and the threat list below, with a divider that is dragged. The split is saved (`split`, between 0.25 and 0.8). The tab uses the whole drawer height and fits the number of rows to the room.
- **MET-02** The damage part reads `C_DamageMeter.GetCombatSessionFromType` for a type and a session. The types are damage done, damage per second, healing done, healing per second, absorbs, interrupts, dispels, damage taken, avoidable damage taken, deaths and enemy damage taken, picked from a menu. The sessions are current and overall. DPS and HPS show the per second value first. A Reset button needs two clicks and calls `C_DamageMeter.ResetAllCombatSessions` out of combat.
- **MET-03** In combat the game gives the amounts, and some names, as secret values. They go to status bars and text only. Nothing is compared, added or divided, every call that touches them is wrapped in `pcall`, and so there is no percent of total on the damage rows. The local player is kept in the last row when the list is longer than the room.
- **MET-04** The game's own meter has to be switched on in its options, because that is what records the data. When it is off or not available the part says so.
- **MET-05** The threat part lists you and your group for a hostile target, from `UnitDetailedThreatSituation` (the call ForeverThreat uses), ranked with whoever has aggro first. Each row has the class colour, a percent coloured at 70, 85 and 95, and a [T] mark. A row whose numbers are secret shows "hidden". Target or focus choice and the gap to the tank are not part of it.
- **MET-06** The aggro warning shows "AGGRO!" in the middle of the screen for 2.5 seconds and plays the raid warning sound when another member held aggro on the target and you now do. A first pull is silent. It has two settings, `warn` and `sound`.
- **MET-07** The game's Damage Meter frame (`DamageMeter`) is hidden while the module runs: at once out of combat, and in combat by making it see-through and hiding it when the fight ends (`hideBlizzard`, `/ggg meters blizzard hide|show`, show needs a reload). ForeverThreat is not touched.
- **MET-08** When combat starts the tab opens and switches to itself when the drawer may move in combat (DRW-09), and does nothing when it may not (`autoOpen`, default on). It is not closed again after combat.
- **MET-09** Data is read at most five times a second from a throttled `OnUpdate`, set by the game's damage meter events and the threat events, and drawn only while the tab is open. The threat read runs always, for the warning. Commands: `/ggg meters` opens or closes the tab, `type <name>`, `session current|overall`, `reset`, `warn on|off`, `sound on|off`, `auto on|off`, `blizzard hide|show` and `check`.

**Saved data** (`ns.db.modules.Meters`): `{ enabled = true, hideBlizzard = true, warn = true, sound = true, split = 0.6, autoOpen = true, damageType = "DamageDone", session = "current" }`.

---

# 8. Slash commands

- **CMD-01** `/ggg` and `/gggui` are the slash commands the addon registers, plus the short forms `/bb` and `/bagbuddy` for `/ggg bags` (BAG-09) and `/foe`, `/friendorfoe`, `/fb` and `/friendbook` for `/ggg foe` (FOE-01). `/ggg config` opens the settings window (CFG-01).
- **CMD-02** With no argument or `help`, the command prints the version and the command list.
- **CMD-03** `/ggg modules` lists registered modules and whether each is on.
- **CMD-04** Unknown input prints one line pointing to `/ggg help`.
- **CMD-05** Module sub-commands (`/ggg <name> ...`) are added by modules through `ns:RegisterCommand(name, handler, helpText)` (MOD-05). `/ggg help` lists every registered sub-command with its help text. The handler gets the rest of the line as one string. A name that is already taken is a programming error and fails loudly at load.
- **CMD-06** The commands of the modules added in 0.20 are `/ggg drawers`, `/ggg chat`, `/ggg objectives`, `/ggg pets`, `/ggg zoning` and `/ggg inventory` and `/ggg meters`, and `/ggg layers swap`. Each is listed in its module's section and in `/ggg help`.

---

# 9. Test requirements

The game cannot run unit tests, so testing has two levels.

- **TST-01** Pure logic (data migration, default merging, sorting, list handling) is kept in functions that do not call game APIs, so they can be tested outside the game with a plain Lua runner.
- **TST-02** The runner and its folder layout (`tests/`) are added by the first step that has pure logic worth testing. The choice is recorded as a decision then.
- **TST-03** Each test names the requirement it verifies, for example `-- Requirement: DAT-03`.
- **TST-04** Everything that touches frames or events is verified by hand in the game. The step report lists the exact things to check and what should be seen.
- **TST-05** After every edit the agent syntax-checks all Lua files and reports the result. Passing a syntax check is not described as "tested".

---

# 10. Implementation steps

Use these **one at a time**. Each block gives the prompt, the requirements covered, acceptance criteria and a demo script.

**Common preamble** (prepend to every step prompt):

> You are implementing GGG UI Manager from SDD v0.4. Work **only** on the step below and do not start later steps. Read the listed sections first. Apply the invariants (section 2) and agent rules (section 11). If anything is ambiguous, contradictory or missing, **stop and ask** before writing code. Syntax-check every Lua file you change. You cannot run the game, so say so explicitly and list what the human must check in game. Finish with the step report in Appendix A, including deviations from the SDD and proposed SDD changes.

## Step 0: Shell and design document (done in the initial commit)

**Read:** 1, 2, 3, 5, 6, 7, 8.
**Delivered:** `GGGUIManager.toc`, `Core.lua` (saved data, migrations, module registry, `/ggg`), this SDD, `docs/PROGRESS.md`, `docs/DECISIONS.md`, README, CLAUDE.md.
**Covers:** SCP-01, SCP-02, SCP-03, STR-01..07, LIF-01..04, DAT-01..03, MOD-01, MOD-02, MOD-04, CMD-01..04.
**Acceptance:** the addon loads with no errors, `/ggg` prints the version and help, `/ggg modules` says there are no modules, and `GGGUIManagerDB` appears in the saved variables file after a logout.
**Demo:** log in, run `/ggg`, `/ggg modules`, then `/reload` and confirm no errors.

## Step 1: Manager additions

**Read:** 2, 5, 7 (MOD-05..07), 8 (CMD-05).
**Status:** defined, not started. The human has not approved it yet.
**Prompt:** Extend `Core.lua` with `ns:RegisterCommand`, the `classes` filter on modules, and the combat queue that runs queued work on `PLAYER_REGEN_ENABLED` (LIF-06). `/ggg help` lists registered sub-commands and `/ggg modules` shows "not for this class" where it applies. No module is added.
**Covers:** MOD-05, MOD-06, CMD-05, LIF-06.
**Acceptance:** the addon loads without errors. `/ggg help` and `/ggg modules` still work.
**Demo:** log in, run `/ggg help` and `/ggg modules`, then `/reload`.

## Step 2: Cluster container and player frame

**Read:** 2, 5, 7.1 (CLU-01..06, CLU-12..15).
**Status:** generated, awaiting the in-game check.
**Prompt:** Add `Modules/Cluster/Cluster.lua` and `PlayerFrame.lua`. Register the module, create the container at the bottom centre of the screen with the layout areas marked by simple placeholder boxes, and build the player frame (name, health bar, power bar) on a secure unit button for `player`. Leave Blizzard's PlayerFrame alone unless `hideDefaults` is on (CLU-15), and record the hide method in `docs/DECISIONS.md`. Pass health and power values straight to the bars and text without comparing or calculating on them (CLU-12), and add `/ggg cluster check`, which prints whether each unit read is a secret value so the human can report it, in and out of combat. If the player is in combat when the module starts, wait until combat ends.
**Covers:** CLU-01..06, CLU-12..15.
**Acceptance:** with no errors, the player frame shows in the inner left spot, with the name, a health bar and a power bar that update as they change. The default player frame is still there. Left-click targets you and right-click opens the menu. `/ggg cluster hide on` and a `/reload` hide the default player frame. After `/reload` in combat, nothing errors.
**Demo:** log in, `/ggg cluster check`, `/reload`, take damage or use an ability that costs power, `/ggg cluster check` in combat, then `/ggg cluster hide on` and `/reload`.

## Step 3: Pet frame (done)

**Covers:** CLU-07, CLU-08. The pet frame at the top of the inner right area, shown only while there is a pet, with the pet's happiness shown as a coloured name and a label. Built on the shared unit frame in `Cluster/UnitFrame.lua`. Confirmed in game.

## Step 4: Hunter module (converted from HunterKit)

**Read:** 2, 5, 7.2, 8.
**Prompt:** Add `Modules/Hunter/` with `Hunter.lua`, `Ammo.lua`, `Pet.lua`, `DeadZone.lua` and `Macros.lua`, ported from the HunterKit addon. Register the module as `Hunter` for Hunters only. Move the commands from `/hk` to `/ggg hunter`. Use the shared pet mood helper for happiness (HUN-08). Do not port the tracking list (HUN-09). Remove the HunterKit addon from the game folder once the module is in place, after keeping a backup copy outside the game folder (HUN-10).
**Covers:** HUN-01..10, SCP-07.
**Acceptance:** the addon loads with no errors on a Hunter and on another class. `/ggg modules` shows Hunter. Each of the five commands works. The HunterKit addon is gone from `Interface\AddOns`.
**Demo:** see HUN-02 to HUN-07 and the checks in the step report.

## Step 5: Pet bar

**Read:** 2, 7.1 (CLU-09, CLU-13, CLU-16).
**Status:** generated, awaiting the in-game check.
**Prompt:** Add `Modules/Cluster/PetBar.lua`. Build ten secure action buttons of the `pet` type in one row under the pet frame, shown only while there is a pet by a secure state driver. Show icon, cooldown, active highlight and an auto-cast mark. Right-click toggles auto-cast and hover shows the game's tooltip. Hide Blizzard's PetActionBar only when `hideDefaults` is on.
**Covers:** CLU-09, CLU-13, CLU-16.
**Acceptance:** with a pet out, the bar shows under the pet frame. Left-click makes the pet attack, follow or stay, and changes its stance, including in combat. The bar disappears when the pet is dismissed. No errors, including after `/reload` in combat.
**Demo:** summon a pet, click each button, dismiss the pet, summon it again in combat if possible.

## Step 6: Action bars 1 to 4, core features

**Read:** 2, 7.1 (CLU-03, CLU-11, CLU-12, CLU-13, CLU-17).
**Status:** generated, awaiting the in-game check.
**Prompt:** Resize the cluster layout for four bars of 3 by 4 buttons and add `Modules/Cluster/ActionBars.lua`. Build the four bars as secure `action` buttons bound to their slots (CLU-11) with the core features of CLU-17: icon, cooldown, count, key text, macro name, unusable and out-of-range colouring, and tooltip. Hide Blizzard's bars only when `hideDefaults` is on. No paging, no proc glow, no borders, no flyouts and no dragging yet.
**Covers:** CLU-03, CLU-11, CLU-17 (core part).
**Acceptance:** with the default bars still visible, the four new bars show the same abilities as the default bars in their slots. Clicking uses the ability, including in combat. Cooldowns, counts and colouring update. No errors, including after `/reload` in combat.
**Demo:** compare each new bar with its default bar, use an ability, watch the cooldown, then `/reload` in combat.

## Step 7: Action bar extras

**Read:** 2, 7.1 (CLU-17).
**Status:** not started.
**Prompt:** Add proc glow, the equipped and active borders and spell flyouts to the action buttons.
**Covers:** CLU-17 (extras).

## Step 8: Hunter widgets (experiment, repeated)

**Read:** 2, 7.2 (HUN-11 to HUN-14), 7.1 (CLU-18).
**Status:** round 1 generated. Round 2 (nine-band range indicator, ammo icon fix) confirmed working by the human in game.
**Prompt:** Add `Cluster:OnBuilt`. Add `Modules/Hunter/Indicators.lua` with the ammo indicator and the first version of the range indicator in the free space under the player frame, and the `/ggg hunter range` probe. Keep the look simple and easy to change. Each round the human reports what is wrong or missing and the widgets change. Record what the probe shows about the client's range data in `docs/DECISIONS.md`.
**Covers:** CLU-18, HUN-11 to HUN-14.
**Acceptance:** with a ranged weapon, the ammo widget shows the ammo icon and count in the player area. With a hostile target, the range widget lights the block that matches the distance and changes when the player or target moves. The probe prints its list. No errors.
**Demo:** target a mob, walk toward and away from it, run `/ggg hunter range` at a few distances, shoot ammo and watch the count.

## Step 12: Camp module

**Read:** 2, 7.3, 7.1 (CLU-18, CLU-19).
**Status:** not started.
**Prompt:** Add the `Camp` module in `Modules/Camp/` with the hearthstone, sleeping bag, campsite area, food and drink buttons (CMP-01 to CMP-12) and `/ggg camp scan`. Add `nextY` to the player area in Cluster and grow the main area by one row (CLU-19). Add the files to the `.toc`.
**Covers:** CMP-01 to CMP-12, CLU-19.
**Acceptance:** with a Hearthstone in the bags, its button shows and uses it, also in combat. Food and drink buttons show the highest level item of each kind and change after the bags change. Campsite items found in the bags get buttons. `/ggg camp scan` prints the bag items. No errors, and no protected changes in combat.
**Demo:** move items in and out of the bags, run `/ggg camp scan`, click each button, and fight with a stack of food in the bags.

## Step 13: Startup module

**Read:** 2, 7.4.
**Status:** not started.
**Prompt:** Add the `Startup` module in `Modules/Startup/Startup.lua` with the login message and `/ggg startup` (STA-01 to STA-05). Add the file to the `.toc` last, so it is registered after the other modules.
**Covers:** STA-01 to STA-05.
**Acceptance:** after login and after `/reload`, two lines appear in chat with the version and the module states. `/ggg startup off` stops them at the next login. No errors.
**Demo:** `/reload`, then `/ggg startup`, then `/ggg startup off` and `/reload`.

## Step 14: Target frames

**Read:** 2, 7.1 (CLU-10, CLU-12, CLU-13, CLU-20 to CLU-24).
**Status:** not started.
**Prompt:** Replace the party strip in `Cluster.lua` with the target strip, 44 px high. Add `Modules/Cluster/TargetFrames.lua` with the four frames, the focus clicks and the hide list. Add the file to the `.toc`.
**Covers:** CLU-10, CLU-20 to CLU-24.
**Acceptance:** with a target, the target frame shows its name, health and the small line, and the target of target frame follows it. Left-clicking the focus frame sets the current target as focus, right-clicking clears it, also in combat. With `hide on`, Blizzard's target and focus frames are gone. No errors.
**Demo:** target a mob and a player, press the focus frame, clear it, and fight with a focus set.

## Step 15: Camp area

**Read:** 2, 7.1 (CLU-03, CLU-18, CLU-19, CLU-25), 7.3 (CMP-02, CMP-06, CMP-13).
**Status:** not started.
**Prompt:** Add the `camp` area to Cluster between action bar 2 and the player area, and put the Camp buttons in it as a grid two wide (CMP-13). Take the Camp row out of the player area and return the main area's extra height to 20.
**Covers:** CLU-03, CLU-19, CLU-25, CMP-02, CMP-06, CMP-10, CMP-13.
**Acceptance:** the Camp buttons sit in their own column beside the player area, in the same places each time. The player area has no Camp row. The Hunter rows are unchanged. No errors.
**Demo:** `/reload`, check the column, add and remove campsite items from the bags.

## Step 16: Hunter button area and traps

**Read:** 2, 7.1 (CLU-19), 7.2 (HUN-15, HUN-16).
**Status:** not started.
**Prompt:** In `Buttons.lua`, put the aspects and the tracking spells on two rows from the left and add the trap row under them. Raise the main area's extra height in `Cluster.lua` to fit three rows. Add the trap names to `/ggg hunter buttons`.
**Covers:** HUN-15, CLU-19.
**Acceptance:** the aspects, tracking and trap spells the character knows show on three rows under the range bar and work in combat. The area fits inside the cluster. No errors.
**Demo:** `/reload`, click a trap, an aspect and a tracking spell, run `/ggg hunter buttons`.

## Step 17: Nameplate range and shot timer

**Read:** 2, 7.2 (HUN-12, HUN-17 as described in the shot timer decision D-023, HUN-19).
**Status:** not started.
**Prompt:** Share the current band and the shot timer state from `Indicators.lua`. Add `Modules/Hunter/Nameplates.lua` with the nameplate bar and `/ggg hunter nameplate`. Add the file to the `.toc`.
**Covers:** HUN-19.
**Acceptance:** with an attackable target and enemy nameplates on, a small range bar with the shot glow shows under the target's nameplate and follows target changes. It is gone with no target and with `nameplate off`. No taint errors.
**Demo:** target mobs at different distances, shoot with Auto Shot, change targets, turn it off and on.

## Step 18: Bags module

**Read:** 2, 7.5.
**Status:** done, awaiting a full check in the game (recorded as step 22 in `docs/PROGRESS.md`).
**Prompt:** Convert the BagBuddy addon into the `Bags` module in `Modules/Bags/` and keep its behaviour (BAG-01 to BAG-10). Import its saved settings once from `BagBuddyDB`. Add the files and `BagBuddyDB` to the `.toc`.
**Covers:** BAG-01 to BAG-10.
**Acceptance:** with the BagBuddy addon off, the bag keys open the combined window, also in combat. The pinned items, sell list and hidden bags from BagBuddy are still there. Junk sells at a vendor. `/ggg bags` and `/bb` work. No errors.
**Demo:** restart the game, open the bags, pin an item, mark one for sale, visit a vendor, and press the bag key in combat.

## Step 19: Player area rework

**Read:** 2, 7.1 (CLU-06, CLU-19, CLU-26), 7.2 (HUN-11, HUN-12, HUN-15, HUN-17, HUN-18, HUN-19), 7.3 (CMP-13, CMP-14).
**Status:** done, awaiting a check in the game (recorded as steps 17 to 21 in `docs/PROGRESS.md`).
**Prompt:** Move the range bar and shot glow to the nameplate only, put the essential cooldowns in one full-width row, move the ammo block beside Feign Death, add the player cast bar under the power bar and move the Hunter parts down to fit.
**Covers:** CLU-26, HUN-11, HUN-12, HUN-17, HUN-18, HUN-19, CLU-19.
**Acceptance:** the player area shows the unit frame, the cast bar, the cooldown row and the three button rows with the ammo block and Feign Death at the right. The nameplate bar sits under the cast bar and does not get covered. The cluster fits its container. No errors.
**Demo:** `/reload`, cast a spell and a channel, shoot Auto Shot at a target, check the nameplate bar while the target casts.

## Step 20: Layers probe

**Read:** 2, 7.6.
**Status:** done, in use (recorded as step 18 in `docs/PROGRESS.md`).
**Prompt:** Add the `Layers` module in `Modules/Layers/Probe.lua` with the event and frame probe and its commands (LAY-01 to LAY-06). Add the file to the `.toc`.
**Covers:** LAY-01 to LAY-06.
**Acceptance:** with the probe on, a layer change and a warning leave lines in `/ggg layers log` and `/ggg layers log keep`. No errors and no taint.
**Demo:** `/ggg layers probe on`, play until a warning shows, then `/ggg layers note warning is showing` and `/ggg layers log keep`.

## Step 21: Bank memory

**Read:** 2, 7.5 (BAG-11 to BAG-14).
**Status:** done, working in the game (recorded as steps 23 and 25 in `docs/PROGRESS.md`).
**Prompt:** Make the Bags module remember what is in the bank when it is open, and add a Bank button to the combined bag window that opens a read only view of it.
**Covers:** BAG-11 to BAG-14.
**Acceptance:** after opening the bank once, the Bank button shows its items without the bank open, 8 columns wide, in the right order, without the keyring. `/ggg bags bank probe` lists the bank bags. The window opens in combat and Escape closes it, with no blocked-action error.
**Demo:** open the bank, close it, click Bank on the bag window, search for an item, then open a talent panel in combat.

## Step 22: Dragging on the action bars and the pet bar

**Read:** 2, 7.1 (CLU-27), 7.3 (CMP-06).
**Status:** done, awaiting a check in combat (recorded as steps 24 and 25 in `docs/PROGRESS.md`).
**Prompt:** Let the action bar and pet bar buttons pick up and drop actions the way the game's own bars do. Let a campsite item named with a trailing Kit match its object.
**Covers:** CLU-27, CMP-06.
**Acceptance:** with Lock Action Bars off, or Shift held, an action can be dragged off one button and dropped on another, on the action bars and the pet bar. A campfire kit named "<object> Kit" appears in the Camp row.
**Demo:** drag a spell between buttons, then turn the lock on and try with and without Shift.

## Step 23: Party module

**Read:** 2, 7.7.
**Status:** done, the preview checked in the game (recorded as step 26 in `docs/PROGRESS.md`).
**Prompt:** Add the `Party` module in `Modules/Party/` with the round members on a bowl-shaped arc above the target of target and focus frames, the mask textures and the preview command. Add the files and the `Textures` folder to the repository and the `.toc`.
**Covers:** PTY-01 to PTY-06.
**Acceptance:** `/ggg party preview` shows four round members with health and power rings, names, levels, effect icons and the two glows, above the target strip. In a real group the members show and hide with their units and the clicks work in combat.
**Demo:** `/ggg party preview`, then join a group and fight.

## Step 24: FriendOrFoe module and addon

**Read:** 2, 7.8.
**Status:** done, the module checked in the game apart from the guild and channel alerts, the standalone addon not yet tried (recorded as steps 27 to 30, 32 to 36 and 38 in `docs/PROGRESS.md`).
**Prompt:** Convert FriendBook into GGG's FriendOrFoe as a module and as a standalone addon from the same shared files, with its old data merged in, the Alts button on the friend rows, the Foes window and menu entry, adding foes from chat names, and the foe alert bars.
**Covers:** FOE-01 to FOE-11.
**Acceptance:** with FriendBook on for one session, the friends and dislikes are merged in and the module stays off, and with it off the module runs. Each friend row with saved characters has an Alts button that opens only that friend's names. The Foes entry opens the Foes window. A foe seen near, speaking, joining the guild or a channel, whispering or in the group raises a bar. A name right-clicked in General chat can be added.
**Demo:** add a foe from chat, stand near them, and watch the bar and the click to target.

## Step 25: Track module

**Read:** 2, 7.9.
**Status:** done, awaiting a check in the game (recorded as steps 39 and 40 in `docs/PROGRESS.md`).
**Prompt:** Add the `Track` module in `Modules/Track/` with the window, the list, the scanner, the alert bars, and the quest log reading. Add the files to the `.toc`.
**Covers:** TRA-01 to TRA-08.
**Acceptance:** a typed name or a target can be added, and a tracked monster that comes into view raises a blue bar and a last-seen entry in the list. A quest that needs one named monster adds it, and finishing the quest takes it off.
**Demo:** `/ggg track`, add a monster nearby, go to it, then accept a quest that wants one named kill.

## Step 26: Settings window and minimap button

**Read:** 2, 6, 7.10.
**Status:** done, awaiting a check in the game (recorded as step 41 in `docs/PROGRESS.md`).
**Prompt:** Build one settings window for the whole manager with a section for each module, and a minimap button for it that OneForAll's minimap collector can gather. Add the files and the saved `config` table.
**Covers:** CFG-01 to CFG-05, DAT-06, STR-08.
**Acceptance:** `/ggg config` opens the window with every section. Changes apply or ask for a reload. The minimap button opens the window and can be dragged, hidden and gathered into OneForAll's tray.
**Demo:** open each section and change a setting, turn the minimap button off and on, and turn on OneForAll's "Collect minimap buttons".

## Step 27: Drawers module

**Read:** 2, 7.11.
**Status:** done, awaiting a check in the game (recorded as steps 47 and 70 in `docs/PROGRESS.md`).
**Prompt:** Add the `Drawers` module in `Modules/Drawers/` with a drawer on each edge, tab buttons, sliding and a `Register` function for other modules. Add the file to the `.toc`.
**Covers:** DRW-01 to DRW-05, INV-14.
**Acceptance:** two drawers slide in and out from the screen edges, tabs swap what a drawer shows, a request in combat waits for the end of combat, and the open tab is remembered after a reload.
**Demo:** `/ggg drawers`, `/ggg drawers open chat`, click another tab, then `/reload`.

## Step 28: Chat module

**Read:** 2, 7.11, 7.12.
**Status:** done, awaiting a check in the game (recorded as steps 48, 49, 66, 71 and 72 in `docs/PROGRESS.md`).
**Prompt:** Add the `Chat` module in `Modules/Chat/` with replacement chat panels in a drawer tab, the groups, the Channels window, folding, reordering, resizing, game notices and the copy window. Add the files to the `.toc`.
**Covers:** CHT-01 to CHT-08.
**Acceptance:** the five panels fill as chat arrives, each can be folded, moved, resized and copied from, and a quest accepted or a full quest log shows in Loot and system.
**Demo:** `/ggg chat test`, whisper yourself, fold a panel, drag a boundary and press Copy.

## Step 29: Pets module

**Read:** 2, 7.11, 7.14.
**Status:** done, awaiting a check in the game (recorded as steps 50 and 77 in `docs/PROGRESS.md`).
**Prompt:** Add the `Pets` module in `Modules/Pets/` with the generated Beastmaster data and its credit, the window, the search and the skills reading. Add the files to the `.toc`.
**Covers:** PET-01 to PET-06, STR-10.
**Acceptance:** the window lists the families and pets and searches them, the credit shows in three places, and `/ggg pets skills` prints what was read from the spell book and Beast Training.
**Demo:** `/ggg pets`, `/ggg pets credits`, open Beast Training and run `/ggg pets skills`.

## Step 30: Objectives module

**Read:** 2, 7.11, 7.13.
**Status:** done, awaiting a check in the game (recorded as steps 52, 69, 73 and 80 in `docs/PROGRESS.md`).
**Prompt:** Add the `Objectives` module in `Modules/Objectives/` with the quest list, the summary block, the ready to turn in list, the quest item strip, the party indicator and the zone quests dialog. Add the files to the `.toc`.
**Covers:** OBJ-01 to OBJ-08.
**Acceptance:** the tab lists the tracked quests with the summary and the turn in list, a quest item can be used from the strip, a party member on the same quest is named, and the zone quests dialog lists the zone's quests by state.
**Demo:** `/ggg objectives`, finish a quest objective, group with someone who shares a quest and press Zone quests.

## Step 31: Zoning module

**Read:** 2, 7.9, 7.14, 7.15.
**Status:** done, awaiting a check in the game (recorded as steps 54, 67, 75 and 77 in `docs/PROGRESS.md`).
**Prompt:** Add the `Zoning` module in `Modules/Zoning/` with the action registry and the actions `trackRares`, `trackQuests` and `trackPetSkills`. Add the files to the `.toc`.
**Covers:** ZON-01 to ZON-05, TRA-10.
**Acceptance:** entering a zone adds its rare beasts and the monsters its quests want to the Track list and puts its quests on the quest tracker, and leaving takes them off again without touching names typed by hand.
**Demo:** `/ggg zoning`, enter another zone, `/ggg zoning quests`.

## Step 32: Inventory module

**Read:** 2, 7.3, 7.5, 7.11, 7.16.
**Status:** done, awaiting a check in the game (recorded as steps 51, 55, 57 to 65, 71 and 72 in `docs/PROGRESS.md`).
**Prompt:** Add the `Inventory` module in `Modules/Inventory/` with the areas, secure item buttons, the Camp area, the Bags area, the pinned strip, the money row and the free slot count, and move the Camp buttons into it. Add the files to the `.toc`.
**Covers:** IVT-01 to IVT-09, BAG-15, CMP-02, CLU-25 (superseded).
**Acceptance:** the tab groups every item, a right-click uses it, the Camp buttons are at the top, Ammo and Bags are pinned at the bottom, and the tab opens with the bag key.
**Demo:** `/ggg inventory`, press the bag key, right-click a food item, drop a bag on a bag slot.

## Step 33: Track areas and the viewing panel

**Read:** 2, 7.9, 7.14.
**Status:** done, awaiting a check in the game (recorded as steps 69, 74 and 75 in `docs/PROGRESS.md`).
**Prompt:** Split the Track window into areas by source and add the viewing panel in the bottom third, with the 3D model and the details from Beastmaster and Questie. Add `Info.lua` to the `.toc`.
**Covers:** TRA-09 to TRA-13.
**Acceptance:** the list shows its areas and folds them, and a click on a name shows its model and details in the panel.
**Demo:** `/ggg track`, click a rare beast, then target a monster and click its name.

## Step 34: Layer swap command

**Read:** 2, 7.6.
**Status:** done, awaiting a check in the game (recorded as step 76 in `docs/PROGRESS.md`).
**Prompt:** Add `/ggg layers swap`, which presses Refresh Now while the game's warning is showing and otherwise asks the LayerSwap addon, and reports whether the layer changed.
**Covers:** LAY-06, LAY-07.
**Acceptance:** with the warning showing, the command presses Refresh Now. Without it and with LayerSwap loaded, it runs `/ls swap` and reports the layer before and after.
**Demo:** target a creature, run `/ggg layers swap`, and read `/ggg layers log keep`.

## Step 35: Drawer pins

**Read:** 2, 7.11.
**Status:** done, awaiting a check in the game (recorded as steps 78 and 79 in `docs/PROGRESS.md`, step 79 removed in step 82).
**Prompt:** Add pinning to the drawer tabs, stacked inwards in the order pinned, and, as a second part that was later removed, move the minimap in from the right edge so the right drawer does not cover it.
**Covers:** DRW-06, DRW-07, DRW-08.
**Acceptance:** a pinned tab stays open, pinned tabs stack inwards in the order pinned.
**Demo:** pin two tabs on the right, open the ordinary drawer, then `/reload` and check they are still pinned.

## Step 36: Meters module and the combat fixes

**Read:** 2, 7.11, 7.16, 7.17.
**Status:** done, awaiting a check in the game (recorded as steps 83 to 85 in `docs/PROGRESS.md`).
**Prompt:** Add a Meters module that takes over the game's damage meter and the basic part of ForeverThreat as one tab of the left drawer, called Battle Report, that opens when combat starts. Make the bag key open the combined bag window in combat.
**Covers:** MET-01 to MET-09, DRW-09, IVT-10, INV-14.
**Acceptance:** the tab shows the damage meter and the threat list, the game's own meter is hidden, the tab opens when combat starts, and the bag key opens the combined bag window in combat.
**Demo:** pull a mob, watch the tab open and the bars fill, press the bag key mid-fight, then `/ggg meters check`.

## Step 9 onward

Not defined in detail. Candidates: paging for bar 1 and key bindings on the new buttons. Each step is written after the previous one has been tested in the game.

---

# 11. Mandatory agent rules

- **AGT-01** Inspect the repository before modifying it.
- **AGT-02** Work only on the requested step and preserve the module boundaries.
- **AGT-03** If the SDD is ambiguous, contradictory or silent on a material decision, **stop and ask**. Do not invent requirements. Use documented defaults for immaterial ones and record them in `docs/DECISIONS.md`.
- **AGT-04** Syntax-check every Lua file after changes (TST-05) and never claim in-game behaviour was verified when it was not.
- **AGT-05** Do not leave the addon unable to load at the end of a step (INV-10).
- **AGT-06** Document new commands, saved data and module behaviour in `docs/` and the README.
- **AGT-07** Record every deviation from the SDD, and every SDD change you recommend, in the step report. Do not edit `docs/SDD.md` unless the human asks. The human owns it.
- **AGT-08** Update `docs/PROGRESS.md` and `docs/DECISIONS.md` as part of each step.
- **AGT-09** Read the human's writing rules before writing any prose for documents, as the global instructions require.
- **AGT-10** Do not commit or push unless the human asks for it in that turn.

---

# 12. Definition of done

For the shell and for every later feature:

- [ ] The addon loads with no errors on the target client.
- [ ] Saved data is created, migrated and merged with defaults (INV-04).
- [ ] Combat behaviour follows INV-01 and INV-02, checked in a real fight where relevant.
- [ ] No new globals beyond INV-03.
- [ ] Every module failure is isolated (INV-07).
- [ ] Documents match the code: SDD, README, PROGRESS, DECISIONS.
- [ ] The step report lists exactly what was and was not verified.

## Known limitations of the shell

- The settings window (section 7.10) covers the modules' settings, but each module's own commands still do more than the window shows.
- There are no modules until step 2, so the addon does nothing visible beyond `/ggg`.
- No automated tests exist until a module has pure logic to test.
- The target client's API may differ from the reference source in places, so each new API call is checked in game.
- The six modules added in 0.20 and the changes to Track and Layers have not been tried in the game, except where their sections say so.

---

# 13. Future seams

- A combat queue helper in `Core.lua` that every module shares (LIF-06).
- A slash sub-command registration helper (MOD-05, CMD-05).
- Profiles (per character, per spec) layered over `ns.db.modules` without changing module code.
- Modules that declare their own options, so the settings window (section 7.10) can build each section from them and `Panels.lua` no longer lists them.
- Folding any remaining personal addons in as modules, one at a time, each with a way to bring over its old saved data. HunterKit was folded in as the Hunter module (section 7.2), BagBuddy as the Bags module (section 7.5) and FriendBook as the FriendOrFoe module (section 7.8).
- A template system: a base template for all classes plus class-specific templates (SCP-06), built on the `classes` field (MOD-06).
- Later, if wanted: a user-movable layout, an edit mode, a grid, third-party wrappers and modules as separate addons (SCP-25). None of these are designed.
- Splitting Cluster into one module per part if it grows too large (D-011).
- A packaging step for release if the addon is ever shared (SCP-23).

---

# Appendix A: Step report template

The agent ends every step with:

```markdown
## Step <n> report (SDD v<version>)
**Requirements addressed:** <IDs>
**Files added/changed:** <list>
**Syntax check results:** <file: OK or error, or "NOT RUN">
**What the human must check in game:** <exact steps and what should be seen>
**Tests added (with Requirement tags):** <list or "none">
**Deviations from the SDD:** <none or list with reason>
**Decisions made (also in docs/DECISIONS.md):** <list>
**Ambiguities / questions for the human:** <list>
**Recommended SDD changes:** <list, referencing IDs>
**Known limitations after this step:** <list>
```

# Appendix B: `docs/PROGRESS.md` and `docs/DECISIONS.md` templates

```markdown
# PROGRESS
| Step | SDD version | Date | Status | Syntax check | In game | Notes |
|---|---|---|---|---|---|---|

# DECISIONS
## D-001 <title>
- **Date / step:**
- **Context:**
- **Decision:**
- **Alternatives considered:**
- **Requirement IDs affected:**
```
