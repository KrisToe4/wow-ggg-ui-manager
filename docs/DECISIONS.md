# DECISIONS

## D-001 One main addon with internal modules
- **Date / step:** 2026-11-18 / step 0
- **Context:** The human wants a main addon called GGG UI Manager that grows over time. Earlier personal addons were separate and each carried its own boilerplate.
- **Decision:** One addon folder with a module registry in `Core.lua`. Features are added as modules, each in its own file, listed in the `.toc`.
- **Alternatives considered:** Several separate addons with a shared library. Rejected for now because it adds a dependency before there is a feature to share.
- **Requirement IDs affected:** SCP-02, MOD-01..05, STR-03

## D-002 Repository root is not the addon folder
- **Date / step:** 2026-11-18 / step 0
- **Context:** The repository holds documents next to the addon, but the game must load only the addon folder.
- **Decision:** The addon lives in `GGGUIManager/` inside the repository. It is linked or copied into `Interface\AddOns`. The README gives the link command.
- **Alternatives considered:** Making the repository root the addon folder and keeping documents elsewhere. Rejected because the documents belong with the code.
- **Requirement IDs affected:** STR-01, STR-02

## D-003 Saved data has a schema version and ordered migrations from the start
- **Date / step:** 2026-11-18 / step 0
- **Context:** Earlier addons changed their saved shape without a plan. A version number is cheap now and expensive later.
- **Decision:** `GGGUIManagerDB.schemaVersion` starts at 1. `Core.lua` runs migrations in order, then merges defaults.
- **Alternatives considered:** Merging defaults only. Rejected because renames and restructures cannot be expressed that way.
- **Requirement IDs affected:** SCP-03, DAT-01..03, INV-04

## D-004 No test runner in the shell
- **Date / step:** 2026-11-18 / step 0
- **Context:** The shell has almost no pure logic. A runner chosen now would be chosen without a feature to test.
- **Decision:** The shell is verified by syntax check and an in-game check. The runner is chosen in step 2, when the first pure logic exists.
- **Alternatives considered:** Adding busted now. Deferred.
- **Requirement IDs affected:** TST-01, TST-02, TST-05

## D-005 Interface 16001, no libraries
- **Date / step:** 2026-11-18 / step 0
- **Context:** The target client is WoW Forever. Earlier personal addons used `## Interface: 16001` successfully.
- **Decision:** Target 16001 and add no libraries. A library needs its own decision (INV-09).
- **Alternatives considered:** Ace3 for saved data and options. Deferred until a feature needs it.
- **Requirement IDs affected:** STR-04, INV-09

## D-006 TrackingList collects names from the minimap tooltip
- **Date / step:** 2026-11-18 / SDD 0.2
- **Context:** The human wants a window listing the objects visible with the active tracking. The game's minimap API has no call that lists tracked objects. It only reports and sets the tracking types.
- **Decision:** Read the game tooltip while the mouse is over the minimap and collect the names. The list is only as complete as the mouse sweep. Step 3 verifies in the game that the tooltip can be read.
- **Alternatives considered:** A tracking-state window that only shows and switches the active type, which is reliable but does not list objects. Kept as a fallback if the tooltip cannot be read.
- **Requirement IDs affected:** SCP-24, TRK-02..04, TRK-09

## D-007 Modules may declare the classes they are for
- **Date / step:** 2026-11-18 / SDD 0.2
- **Context:** The human plans a template system with a base template and class-specific ones, starting with Hunter.
- **Decision:** Add an optional `classes` list to a module. Core starts the module only for those classes. Templates themselves are not designed yet.
- **Alternatives considered:** Designing the template system now. Rejected as too much before the first module works.
- **Requirement IDs affected:** SCP-05, SCP-06, MOD-06, MOD-07

## D-008 Larger ideas parked, not recorded
- **Date / step:** 2026-11-18 / SDD 0.2
- **Context:** An earlier round described a grid front end, an edit mode, replacing default interface pieces, third-party wrappers and modules as separate addons. The human decided it was too much to start with and asked to drop it.
- **Decision:** None of it is in the SDD except a one-line non-goal (SCP-25). D-001 stays: modules are files inside this addon for now.
- **Alternatives considered:** Keeping the notes in a parked file. The human chose to drop them.
- **Requirement IDs affected:** SCP-25

## D-009 TrackingList dropped as the first module
- **Date / step:** 2026-11-19 / SDD 0.3
- **Context:** HunterKit's tracking list was tried in the game as a test of the hover-collect idea (D-006). The client returns minimap tooltip text as a "secret" string. Addon code cannot index, compare or sort it, and the list stayed empty.
- **Decision:** Remove TrackingList and its requirements (TRK-01..10) from the SDD. D-006 no longer applies. The first module is not chosen yet. D-007 (the `classes` field) stays.
- **Alternatives considered:** A tracking-state switcher window that shows and changes the active tracking type. The human did not want it as the first module.
- **Requirement IDs affected:** SCP-04, SCP-24, MOD-06, steps 1 to 3

## D-010 Replacing the default frames is back in scope for Cluster only
- **Date / step:** 2026-11-19 / SDD 0.4
- **Context:** D-008 dropped replacing default interface pieces as too much to start with. The human has now chosen a first module that replaces the player frame, pet frame, pet bar, party frames and action bars 1 to 4, in a fixed compact layout at the bottom centre.
- **Decision:** Replacement is allowed for the pieces listed in SDD section 7.1 only. The grid, edit mode, profiles, third-party wrappers and separate-addon modules stay dropped. The layout is fixed and not user-movable.
- **Alternatives considered:** Starting with a smaller module first. The human chose this one.
- **Requirement IDs affected:** SCP-04, SCP-20, SCP-25, CLU-01..14

## D-011 Cluster builds its own frames and is one module
- **Date / step:** 2026-11-19 / SDD 0.4
- **Context:** Blizzard's unit frames and action bars are protected and cannot be changed in combat. Two choices were put to the human: build new frames and hide Blizzard's, or move and restyle Blizzard's. A second choice was one module per part or one module for the whole cluster.
- **Decision:** Build new secure frames and hide Blizzard's. Keep everything in one module, Cluster, with one file per part. The hide method is decided in step 2.
- **Alternatives considered:** Moving Blizzard's frames, which cannot be changed in combat and may be repositioned by the game. One module per part, which can be adopted later if Cluster grows too large.
- **Requirement IDs affected:** CLU-01..04, CLU-13

## D-012 Default frames stay visible until the human turns hiding on
- **Date / step:** 2026-11-19 / SDD 0.5, step 2
- **Context:** The human does not want Blizzard's frames hidden while the cluster is still being built.
- **Decision:** Cluster has a `hideDefaults` setting, off by default. `/ggg cluster hide on|off` changes it and a reload applies it. When on, Blizzard's frame is moved under a hidden frame and its events are unregistered. Nothing of Blizzard's code is edited. The move runs out of combat through `ns:AfterCombat`.
- **Alternatives considered:** Calling Hide and hooking Show, which is blocked in combat for protected frames. Not chosen.
- **Requirement IDs affected:** CLU-04, CLU-15

## D-013 Secret values go straight to bars and text
- **Date / step:** 2026-11-19 / step 2
- **Context:** The reference API documentation marks UnitHealth as returning secret values, and UnitHealthMax, UnitPower and UnitPowerMax as secret when restricted. The same documentation allows secret arguments to StatusBar SetValue and SetMinMaxValues and to FontString SetText and SetFormattedText from addon code.
- **Decision:** The player frame passes these values directly to the bars and `SetFormattedText` and never compares or calculates with them. `/ggg cluster check` reports which reads are secret on the real client.
- **Alternatives considered:** Calculating percentages in Lua, which fails on secret values.
- **Requirement IDs affected:** CLU-12

## D-014 One shared unit frame builder, and a secure unit watch for the pet
- **Date / step:** 2026-11-19 / step 3
- **Context:** The pet frame needs the same name, health and power display as the player frame, and more frames (party) follow.
- **Decision:** `Cluster/UnitFrame.lua` builds one secure unit frame from options. The player frame was moved onto it. The pet frame uses `RegisterUnitWatch`, so the game shows and hides it securely when the pet appears or goes, even in combat, and it refreshes on `UNIT_PET`.
- **Alternatives considered:** Copying the player frame code. Rejected because the party frames would make it four copies. Showing and hiding the pet frame from addon code, which is blocked in combat.
- **Requirement IDs affected:** CLU-07, CLU-08, CLU-13

## D-015 Pet happiness comes from the damage bonus, through C_PetInfo
- **Date / step:** 2026-11-19 / step 3
- **Context:** The classic global `GetPetHappiness` does not exist on this client. `C_PetInfo.GetPetHappiness` does and returns happiness, a damage bonus and loyalty. The human's installed Huntmaster addon also prefers the damage bonus as the most reliable signal.
- **Decision:** Use `C_PetInfo.GetPetHappiness` (global as fallback). Map the damage bonus to a mood: 115 or more is Happy, 90 or more is Content, below that is Unhappy. Use the plain happiness value if there is no damage bonus. The mood is refreshed by the event and once a second while the pet frame shows.
- **Alternatives considered:** Reading Blizzard's pet happiness face. Not needed.
- **Requirement IDs affected:** CLU-07

## D-016 HunterKit becomes the Hunter module and the old addon is removed
- **Date / step:** 2026-11-19 / SDD 0.6, step 4
- **Context:** The human will not use HunterKit outside the UI manager. Its parts (ammo, pet, dead zone, macros) are small and fit the module contract.
- **Decision:** Port them into one module, `Hunter`, for Hunters only, with commands under `/ggg hunter`. Drop the tracking list (D-009). Pet mood uses a shared helper `ns.GetPetMood()` in `Core.lua`, also used by the Cluster pet frame (D-015). Remove the HunterKit addon from the game folder. A backup copy was kept in the session scratchpad. Saved data of HunterKit is not migrated because the defaults are the same.
- **Alternatives considered:** One module per tool. Rejected as too small to be worth separate modules. Migrating `HunterKitDB`. Rejected because only default values were in use.
- **Requirement IDs affected:** SCP-07, HUN-01..10

## D-017 Pet bar uses the secure pet action type
- **Date / step:** 2026-11-19 / SDD 0.7, step 5
- **Context:** Blizzard's pet bar buttons call `CastPetAction` from the game's own secure code. Addon code cannot rely on calling it in combat. The reference `SecureTemplates.lua` shows that `SecureActionButtonTemplate` has a built-in `pet` action type that casts a pet action from an `action` slot attribute.
- **Decision:** Build the pet bar from ten `SecureActionButtonTemplate` buttons with `type1 = "pet"` and `action = slot`, shown by a secure visibility state driver on `[@pet,exists]`. Right-click auto-cast uses a secure macro (`/petautocasttoggle <ability>`) because `TogglePetAutocast` is protected: an insecure call raised ADDON_ACTION_FORBIDDEN in the game. The macro text is set out of combat through `ns:AfterCombat`. The tooltip runs from an insecure script. Dragging and key bindings on the new buttons are left out.
- **Alternatives considered:** Copying Blizzard's `PetActionButtonTemplate`, which pulls in the Mainline action bar mixins and calls protected functions from addon code.
- **Requirement IDs affected:** CLU-09, CLU-13, CLU-16

## D-018 Secure pet buttons ignore the key-down option
- **Date / step:** 2026-11-19 / step 5
- **Context:** The secure action button template acts on the press when the game option "cast action keys on key down" is on. The pet bar buttons registered for the release only, so clicks did nothing.
- **Decision:** Set the attribute `useOnKeyDown = false` on every pet bar button so they act on the mouse release. Confirmed in game.
- **Alternatives considered:** Registering for both press and release, as Blizzard's action buttons do. Not needed for mouse-only buttons.
- **Requirement IDs affected:** CLU-09

## D-019 Action bars use Blizzard's slots, no paging, duration-object cooldowns
- **Date / step:** 2026-11-19 / SDD 0.8, step 6
- **Context:** The human wants the four action bars as 3 by 4 grids, with core button features first and no paging for bar 1 yet. The reference source gives the page numbers of the multi bars (right 3, left 4, bottom right 5, bottom left 6, 12 slots a page). The API documentation marks cooldown values as secret when cooldowns are restricted.
- **Decision:** Bar 1 is slots 1 to 12, bar 2 (bottom left) 61 to 72, bar 3 (bottom right) 49 to 60, bar 4 (right) 25 to 36. Buttons are `SecureActionButtonTemplate` with `type = "action"` and the `action` attribute set to the slot, with no button ID so the template uses the attribute. Cooldowns use `C_ActionBar.GetActionCooldownDuration` and `SetCooldownFromDurationObject` when they exist. Key bindings stay on the game's commands and the buttons only show the key text. The slot numbers are checked in game with `/ggg cluster bars`.
- **Alternatives considered:** Paging with a secure state driver, left for a later step. Per-button key bindings, left for a later step.
- **Requirement IDs affected:** CLU-11, CLU-17

## D-020 Hunter widgets are an experiment with a range probe first
- **Date / step:** 2026-11-19 / SDD 0.9, step 8
- **Context:** The human wants an ammo indicator and a visual range indicator in the player area and expects a lot of trial and error. The game has no call that returns the exact distance to a hostile target, only yes or no checks (interact distances, spell ranges).
- **Decision:** Build a first rough version from the checks the client offers: four bands in round 1 (melee from Raptor Strike, dead zone from the 9.9 yard interact check, ranged from Auto Shot, and far). Add `/ggg hunter range` to print every measurement the client gives, so the next iteration can use what really changes with distance. The widgets are placed through the new `Cluster:OnBuilt` hook. Party frames are postponed until the human has a group to test with.
- **Alternatives considered:** Waiting for exact distances. Not available. Designing the final look first. The human prefers to try and adjust.
- **Requirement IDs affected:** CLU-18, HUN-11..14

## D-021 Range bands come from item ranges and the Auto Shot rule
- **Date / step:** 2026-11-19 / SDD 0.10, step 8 round 2
- **Context:** In the game Raptor Strike reported "in range" at every distance, so the melee band was always lit. The Huntmaster addon already works on this client and uses an item range ladder plus Auto Shot. The ammo icon from the item lookup was also empty.
- **Decision:** Nine bands: melee, dead zone, 10, 15, 20, 25, 30, 35 yards and Max. The yard bands use `C_Item.IsItemInRange` with items of known reach. Melee needs Raptor Strike in range and Auto Shot out of range. Dead zone is inside about 20 yards with Auto Shot refusing. The ammo icon comes from `GetInventoryItemTexture` on the ammo slot. The human confirmed both work in game.
- **Alternatives considered:** Keeping the interact distance checks. They only give one yes or no step near 10 yards.
- **Requirement IDs affected:** HUN-11, HUN-12, HUN-13

## D-022 Hunter spell buttons are secure spell buttons that show only known spells
- **Date / step:** 2026-11-19 / SDD 0.10, step 9
- **Context:** The human wants buttons to set the Aspect and the Tracking type in the player area, and buttons for the pet actions (Call Pet, Revive Pet, Dismiss Pet, Feed Pet, Mend Pet, Tame Beast, Beast Training, Beast Lore) in the pet area. The player area had only about 20 px of free height left.
- **Decision:** Each button is a `SecureActionButtonTemplate` with `type = "spell"` and the spell name, so it casts the highest known rank and works in combat. A spell counts as known when the game returns data for its name. Unknown spells are hidden and the rest are packed from the left, only out of combat. The Mend Pet button casts on the pet and is one of three wide 30 px buttons (Call Pet, Mend Pet, Beast Training) in a row under the small pet row so they are easy to click. The Cluster main area grows by 20 px for one player row (aspects from the left, tracking from the right). The pet row sits under the pet bar. The human chose to add Call Pet. `/ggg hunter buttons` lists which names the game finds, because the spell names are unchecked on this client.
- **Alternatives considered:** Scanning the spellbook for aspects, left out because the names are enough and the scan differs between clients. Putting the rows beside the range widget, which left too little room.
- **Requirement IDs affected:** CLU-19 (proposed), HUN-15, HUN-16 (proposed)

## D-023 The shot timer is a glow over the range bar, driven by Auto Shot events
- **Date / step:** 2026-11-19 / SDD 0.10, step 10
- **Context:** The human wants a ranged shot timer in the player area, shown as a glow that sweeps over the range bar from left to right with the shot timing.
- **Decision:** A status bar glow and a bright edge sit over the range bar. A new cycle starts each time `UNIT_SPELLCAST_SUCCEEDED` reports Auto Shot (spell 75) for the player, and it lasts as long as the ranged speed from `UnitRangedDamage`. The glow is shown only while `START_AUTOREPEAT_SPELL` says Auto Shot is on. Your ranged speed is a secret value, so it only goes to a status bar. Whether the shot is ready is judged from the measured gap between two shots, so the bright edge shows from the second shot on. It is redrawn about 30 times a second while shown, which is the one place a faster tick than 0.1 s is used. Moving, haste changes and the half second wind-up are not modelled yet.
- **Alternatives considered:** Reading the wind-up from a cast bar event, left for a later round once the basic timing is checked in game.
- **Requirement IDs affected:** HUN-17 (proposed)

## D-024 The essential cooldowns are our own icon row from the Cooldown Manager's list
- **Date / step:** 2026-11-19 / SDD 0.10, step 11
- **Context:** The human wants the Essential Cooldowns frame in the player area, to the right of the ammo icon and count. A first try moved Blizzard's `EssentialCooldownViewer` into a holder. The move was accepted (parent and anchor were ours, the frame was shown with six icons) but the frame and its icons never got a screen position (`GetRect` and `GetCenter` returned nothing), so nothing was drawn. The client appears to hide that frame's geometry from addons.
- **Decision:** Draw our own row of icons in the holder. The list comes from the Essential Cooldowns frame's `GetCooldownIDs` when it exists, otherwise from `C_CooldownViewer.GetCooldownViewerCategorySet`. Each cooldown ID is turned into a spell with `C_CooldownViewer.GetCooldownViewerCooldownInfo` (the override spell when there is one). Icons show the spell texture, a cooldown swipe through the duration object API and a spell tooltip, and shrink to fit up to ten. Blizzard's own frame is left where it is, so the human can set the Cooldown Manager's visibility to hidden if the duplicate is not wanted. `/ggg hunter cooldowns` prints the list and what each ID resolves to.
- **Alternatives considered:** Re-anchoring Blizzard's frame in other ways, which could not be diagnosed because its position is hidden. Dropping the feature.
- **Requirement IDs affected:** HUN-18 (proposed)

## D-025 Managed default frames are told to stay hidden
- **Date / step:** 2026-11-19 / SDD 0.10, step 11
- **Context:** With hiding on, the Blizzard pet frame and the essential cooldowns frame stayed visible. Both are managed frames (`PlayerBottomManagedFrameTemplate` and `BottomManagedFrameTemplate`). Blizzard's layout code moves a managed frame back into its container whenever it is shown, which pulled them out of the hidden frame. The cooldowns frame was also not on the hide list at all.
- **Decision:** When hiding a default frame, set its `ignoreFramePositionManager` flag, remove it from the managed containers' `showingFrames` lists, move it to the hidden frame, and hook `SetParent` so that anything that moves it back is undone after combat. Modules that replace a default frame hand its name to `Cluster:ReplaceDefaultFrame`, and the Hunter cooldowns part does so for `EssentialCooldownViewer`. All of it applies only when `hideDefaults` is on.
- **Alternatives considered:** Hiding the frames with alpha 0, which leaves them taking mouse input and space in the layout.
- **Requirement IDs affected:** CLU-04, CLU-15

## D-026 Camp buttons use a macro `/use item:<id>`, and food or drink is told apart by tooltip words
- **Date / step:** 2026-11-20 / SDD 0.11, step 12
- **Context:** The Camp row needs secure buttons that use an item by ID, also for campfires that open a ground targeting reticle. Food and drink need to be told apart on a client that may hide tooltip text.
- **Decision:** Each button is a `SecureActionButtonTemplate` of type `macro` with `macrotext = "/use item:<id>"`, set out of combat. The ID form works for any item and the reticle behaves as if the item were clicked in the bag. Food and drink are told apart in this order: the tooltip words "eating" (food, also when both words appear) and "drinking" (drink), then the spell the item casts ("Food" or "Drink"), then name words with whole-word matching. Only a tooltip result is cached. The campsite items are matched by exact name or by the spell they cast, because their item IDs are not known (docs/IDS.md).
- **Alternatives considered:** `type="item"` with the item name, which depends on the name being unique and loaded. Matching campsite names by part of the name, which would match unrelated items.
- **Requirement IDs affected:** CMP-03, CMP-06, CMP-07, CMP-09 (the tooltip words were suggested by the human)

## D-027 The startup message prints from a short timer, not at once
- **Date / step:** 2026-11-20 / SDD 0.12, step 13
- **Context:** Other addons print their own load messages at login, and a message printed at once would scroll up under them.
- **Decision:** The Startup module prints two lines 2 seconds after its `Enable`, which runs at `PLAYER_LOGIN`. It is registered last so it lists every module. Turning the message off sets the module's own `enabled` flag, so no extra setting exists.
- **Alternatives considered:** Printing at `PLAYER_ENTERING_WORLD`, which also fires on every zone change.
- **Requirement IDs affected:** STA-02, STA-03, STA-04

## D-028 The focus frame stays visible when empty and uses focus macros for its clicks
- **Date / step:** 2026-11-20 / SDD 0.13, step 14
- **Context:** The human wants left-click on the focus frame to set the current target as focus and right-click to clear it. A frame hidden by unit watch when there is no focus could not be clicked to set one.
- **Decision:** The focus frame is not registered with the unit watch. It always shows, dim and reading "No focus", and its clicks are secure macros (`/focus` and `/clearfocus`), so they work in combat. The other three frames use the unit watch. The frame therefore no longer targets the focus or opens the unit menu. The party strip is replaced by the target strip and the party frames are postponed again.
- **Alternatives considered:** A separate small "set focus" button beside a unit-watched frame. Shift-click for targeting the focus, left for later if the human wants it.
- **Requirement IDs affected:** CLU-10, CLU-20, CLU-21, CLU-22

## D-029 The cooldown row reads only C_CooldownViewer, never the viewer frame's Lua methods
- **Date / step:** 2026-11-21 / SDD 0.13, step 11 (fix)
- **Context:** An error appeared in Blizzard's Tracked Buffs viewer (`CooldownViewer.lua`, `CheckAuraAddedAlertTriggers`): a table could not be accessed while tainted by GGGUIManager. The Cooldowns part called `EssentialCooldownViewer:GetCooldownIDs()`, which reads the Cooldown Manager's shared data provider from addon code.
- **Decision:** The row takes its list only from `C_CooldownViewer.GetCooldownViewerCategorySet`, a C function that leaves no taint in Lua state. The list may not follow the order set in the Cooldown Manager's own settings. The cause is not proven, so if the error comes back the burying of the cooldown viewer frames (D-025) is the next suspect.
- **Alternatives considered:** Keeping the frame's method inside `securecallfunction`, which was not tried.
- **Requirement IDs affected:** HUN-18 (proposed)

Addendum to D-028 (2026-11-21): the focus button's `unit` attribute is `none`, not `focus`. Blizzard's secure click code returns without acting when the unit exists not (`SecureTemplates.lua`, around line 722), so a button for an empty focus could never be clicked. The frame's own updates still read the real `focus` unit.

## D-030 Camp is an area of Cluster, two buttons wide, with fixed slots
- **Date / step:** 2026-11-21 / SDD 0.14, step 15
- **Context:** The human wants the camping buttons out of the player area and in their own place beside it. A column one button wide would hold only two campsite objects after the four fixed buttons, so the human chose two wide.
- **Decision:** Cluster gets an area `camp` (46 px wide, as tall as the main area) between action bar 2 and the player area. The player, pet and target strip, and bars 3 and 4 move right by its width, and the container is centred, so the cluster is wider. The Camp module fills the area as a grid two wide with fixed slots: hearthstone, bag, drink and food first, then up to eight campsite objects. Each slot is positioned once at build time, so a missing item leaves a gap and the others never move. `EXTRA_H` goes back to 20 and `nextY` is kept for the Hunter rows.
- **Alternatives considered:** One wide, which holds too few campsite objects. A packed layout that closes gaps, which makes buttons move under the mouse.
- **Requirement IDs affected:** CLU-03, CLU-19, CLU-25, CMP-02, CMP-13

## D-031 Hunter buttons are three rows from the left, with traps added
- **Date / step:** 2026-11-21 / SDD 0.15, step 16
- **Context:** The human wants the aspects and tracking combined as one area and a traps area added in the player cluster.
- **Decision:** Aspects, tracking and traps are three rows of 22 px secure spell buttons under the range bar, each growing from the left. The old shared row with tracking growing from the right is gone. `EXTRA_H` rises to 58 so the rows fit, which also makes the Camp column taller. Traps are plain spell buttons with no active tint. `Buttons.lua` keeps the `fromRight` option in `BuildRow` unused.
- **Alternatives considered:** Traps as a third group in the aspect row, which would leave too little room for nine aspect buttons.
- **Requirement IDs affected:** HUN-15, CLU-19

## D-032 The nameplate bar reuses the player bar's band and shots, and only reads the nameplate
- **Date / step:** 2026-11-24 / SDD 0.16, step 17
- **Context:** The human wants the range and shot timers on the target's enemy nameplate. A second range measurement would double the range checks, and anything written to a Blizzard nameplate frame risks taint like the cooldown viewer error (D-029).
- **Decision:** `Indicators.lua` stores the band it measured in `Hunter.bandNow`, shares the shot state through `Hunter.ShotState()` and feeds extra status bars listed in `Hunter.shotBars` on each Auto Shot, so the hidden shot speed is still only passed to status bars. `Nameplates.lua` has one frame of its own that it parents to the target's nameplate and anchors under that nameplate's health bar. It only reads fields of the nameplate (`UnitFrame`, `healthBar`) and skips a forbidden plate. The bar is a fixed 98 px wide. It depends on the player-area range bar running, so it shows nothing when Cluster is off.
- **Alternatives considered:** A separate range check for the bar, and sizing the bar to the nameplate width, which may be hidden from addons like the cooldown viewer's position was.
- **Requirement IDs affected:** HUN-19

## D-033 Layer refresh detection starts as a read-only probe
- **Date / step:** 2026-11-24 / step 18 (probe)
- **Context:** WoW Forever warns about five minutes before a forced layer change, with Refresh Now and Okay buttons and an arrow near the chat box. The pages found give no event name, frame name or API for it, and Blizzard's 12.1.5 UI source in the reference folder has no code for it. Whether an addon can detect it is not known.
- **Decision:** Build a Layers module with only a probe. It listens to every game event (muting the everyday ones after a 20 second learning period), logs chat lines, and once a second reports Blizzard frames that become visible, with their names and texts. A frame whose name or text holds refresh, layer, phase or shard is watched, so its countdown text is logged as it changes. The log is saved with the character (500 lines). The probe only reads, so it cannot taint (D-029). The real warning module is designed after the log shows what the client exposes.
- **Alternatives considered:** Guessing event names and building the countdown now, which would likely not work. Reading the NPC GUID for the layer number, which only shows the layer after a change.
- **Requirement IDs affected:** none yet

**Addendum to D-032 (2026-11-25):** the bar is anchored under the plate's cast bar when it has one, because a cast covered it under the health bar. A hidden cast bar keeps its place, so the bar does not jump when a cast starts. Without a cast bar it hangs 16 px under the health bar.

## D-034 The player area loses the range bar and shot glow, the cooldown row takes its place
- **Date / step:** 2026-11-25 / step 19
- **Context:** The range and shot timer now show on the target's nameplate (D-032), so the copies in the player area are not needed. The human chose a bigger single cooldown row over a two row wrap.
- **Decision:** `Indicators.lua` no longer draws the range segments or the shot glow. It still measures the range ten times a second on a plain frame and keeps the shot state, because the nameplate bar reads `Hunter.bandNow` and `Hunter.ShotState()`. The range check is skipped when the nameplate bar is turned off. The ammo widget stays alone at the top left. `Cooldowns.lua` uses the row under it, the full width of the area, with icons up to 30 px (they shrink when there are many). `EXTRA_H` rises from 58 to 68 for the taller row, which makes the Camp column and the cluster 10 px taller. This replaces the note in D-032 that the nameplate bar depends on the player-area range bar.
- **Alternatives considered:** Two rows of 22 px icons with nothing below moving, and tall 44 px icons beside a small ammo block.
- **Requirement IDs affected:** HUN-11, HUN-12, HUN-17, HUN-18, HUN-19, CLU-19

## D-035 The ammo block moves beside Feign Death and the cooldown row moves up
- **Date / step:** 2026-11-25 / step 20
- **Context:** With the range bar gone (D-034) the ammo widget was alone in its row. The human asked to move it down beside the Feign Death button, with the icon on top and the count under it.
- **Decision:** The ammo block is 34 px wide and as tall as the three button rows (74 px), directly left of Feign Death. `Buttons.lua` shares `FEIGN_W`, `ROW_GAP` and the three-row height through the `Hunter` table, and `Indicators.lua` exports `AMMO_W` for the row width, so the sizes are written once. The ammo row disappears, so the essential cooldowns row sits right under the unit frame, and `EXTRA_H` drops to 42 to remove the empty row (the cluster is 26 px shorter than at step 19). The three rows lose 34 px of width, so a row shows six 22 px buttons before it would run into the ammo block, which is enough for the spells a hunter knows at this level but is worth watching as more are learned. With no ammo the count reads 0 in red, because the block is too narrow for the words.
- **Alternatives considered:** Keeping the freed row empty for later use, and putting the ammo block on the left of the three rows.
- **Requirement IDs affected:** HUN-11, HUN-15, HUN-18, CLU-19

## D-036 A player cast bar under the power bar, and the Hunter parts move down
- **Date / step:** 2026-11-25 / step 21
- **Context:** The human asked for the cast bar below the mana bar and for the Hunter components to move down in the player area.
- **Decision:** `PlayerFrame.lua` builds a 14 px cast bar under the unit frame (2 px gap), driven by the player's spell cast events, with values read in a guarded call because they may be secret. `Cluster.PLAYER_CAST_H` (16) tells `Indicators.lua` how far to push the cooldown row, which pushes the button rows and the ammo block, since they follow `Hunter.playerWidgetsBottom`. `EXTRA_H` rises to 58 for the extra height. Blizzard's `PlayerCastingBarFrame` hides with the other default frames when that setting is on. The pet side is unchanged.
- **Alternatives considered:** Putting the cast bar inside the unit frame by making it taller.
- **Requirement IDs affected:** CLU-06, CLU-19, HUN-18

## D-037 BagBuddy becomes the Bags module
- **Date / step:** 2026-11-25 / step 22
- **Context:** The human asked to convert BagBuddy into a module of the manager and keep it essentially the same, and said BagBuddy would be disabled in game.
- **Decision:** The code is moved over with only the changes the move needs. BagBuddy's own `ns.db` is the module's saved settings (`ns:ModuleDB("Bags")`), its helpers hang on the `Bags` table (`Bags.Config`, `Bags.Pinned`, `Bags.SellList`, `Bags.NewItems`), frame names start with `GGGUIManagerBags`, chat messages use the manager's prefix, and BagBuddy's `Init` became `Bags:Start` called from the module's `Enable`. The settings are imported once from `BagBuddyDB`. The `.toc` lists `BagBuddyDB` as a saved variable so the game loads it even while the BagBuddy addon is off, and the import never writes to it. The module checks that BagBuddy is not loaded and stays off if it is, because both replace the same global bag functions. The replacement of Blizzard's bag functions (`ToggleAllBags` and the rest) is kept as BagBuddy did it, which goes against the taint rule in INV-02 and is worth revisiting. Turning the module off needs a `/reload` to bring the default bags back. `/bb` and `/bagbuddy` stay as short commands beside `/ggg bags`.
- **Alternatives considered:** Starting the window over in the Cluster style, and leaving the settings behind and starting empty.
- **Requirement IDs affected:** none yet, a Bags section is recommended for the SDD

## D-038 Bank memory is read at run time from the bag IDs after the player's own bags
- **Date / step:** 2026-11-25 / step 23
- **Context:** The human wants the Bags module to remember the bank and show it read only. The reference Blizzard source (12.1.5) has character bank tabs as bag IDs 6 to 11 and account bank tabs 12 to 16, but WoW Forever may use the older bank (main slot -1 and bank bags after the player's bags).
- **Decision:** While the bank window is open, the module reads bag ID -1 and the twelve IDs after the player's last bag, and keeps every one that reports slots. A scan that finds no slots changes nothing, so a bank that has not loaded never wipes the memory. Each character's record is saved in `chars[<name>-<realm>].bank` as the time seen and, per bag, its size and the item link, count, icon and quality of each used slot. The window is plain frames with the game's item tooltip, 12 visible rows scrolled with the mouse wheel, and a search that dims non matching items. The account bank, if this client has one and the scan finds it, is stored with the rest and shown after the character bank. `/ggg bags bank probe` prints the bag IDs found so the guess can be corrected.
- **Alternatives considered:** Fixed bag IDs for one client version, and a separate window for each bank tab.
- **Requirement IDs affected:** BAG-04, BAG-09, and new BAG-11 to BAG-15 recommended

Addendum to D-038 (2026-11-25): the first probe in game showed bag -1 is the 32 slot keyring, not bank storage, so it is not scanned. The bank is bag 6 plus the bank bags after it, and no account bank exists in this client. The remembered window uses 8 columns to match the game's own bank window.

## D-039 Cluster action bar buttons use the game's own drag rule

The buttons call `PickupAction` and `PlaceAction` from plain `OnDragStart` and `OnReceiveDrag` scripts, as the game's own bars do (Blizzard `ActionBarActionButtonMixin`). The rule is: pick up when the Lock Action Bars setting is off or the pickup modified click (Shift) is held. The lock is read from `Settings.GetValue("lockActionBars")` inside a pcall, with the console variable as a fallback. Nothing of the game's own bars is written to.

The pet bar uses the same rule through `Cluster.BarsLocked` and `PickupPetAction`, as the game's `PetActionButtonMixin` does.

## D-040 The bag window is not listed in UISpecialFrames, a stand-in frame is

The game's panel code hides every frame named in `UISpecialFrames` when another panel opens or Escape is pressed. The bag window is protected (it holds secure item buttons), and a hide of it from that code is blocked in combat and logged as `ADDON_ACTION_BLOCKED`, because our write to the list taints the entry. A plain unprotected frame, `GGGUIManagerBagsEscape`, is listed instead. It is shown and hidden with the bag window, and when the game hides it the bag window is hidden too, only out of combat. In combat Escape passes on to the game menu and the close button still works. The remembered bank window is plain, so it stays listed directly.

## D-041 Party members are round portraits on a bowl-shaped arc, built with mask textures

The human wants a limited HUD near the centre of the screen, so the party sits on a half circle opening upward, just above the target of target and focus frames (the middle two frames of the Cluster target strip). Members 1 to 4 run left to right and the two outer ones sit higher. Each member is a round portrait with a health ring, a thinner power ring inside it, the name under it, the level in a corner and up to three debuff icons above it, with a white glow for the current target and a coloured glow for a dispellable debuff. You are not on the arc, only party 1 to 4. Raids are not covered.

Rings are ordinary status bars that fill from the bottom, cut to a ring with a `MaskTexture` from a generated image (`Textures/Disc.tga`, `Textures/Ring.tga`, 128 by 128, white with an alpha edge). The health and power values go to the bars untouched, so the rings keep working when the game hides them as secret values (D-013). The click area stays a square secure unit button (left-click targets, right-click opens the unit menu, both in combat) and a secure unit watch shows it with its unit. Aura details are passed straight to the icons and only readable values are examined. The layout numbers (size 60, radius 170, angles -60, -21, 21 and 60 degrees) are defaults to adjust after seeing them in the game. The default `PartyFrame` is hidden with the other default frames when Cluster hides them (CLU-15). Not in the SDD yet. Recommended: a Party module section and a Cluster note that CLU-10 (postponed party frames) is replaced by it.

## D-042 FriendBook becomes GGG's FriendOrFoe, one set of shared files for an addon and a module

The human wants to give the addon to other people and also have it as a module of the UI manager for their own game. Both come from the same four shared files (`Friends.lua`, `Window.lua`, `Dislikes.lua`, `Alerts.lua`), kept in the new repository folder `GGG-FriendOrFoe`. Each version has a small entry file that creates the `FOE` table the shared files fill in, and gives it a prefix, the command text and the table to save data in. `Main.lua` is the standalone entry and `module/Module.lua` is the module entry. The shared files use only the `FOE` table, never `ns.db` or other names, so they cannot clash with the UI manager's own namespace. `tools/sync-module.py` copies the shared files and the module entry into `Modules/FriendOrFoe/` and marks the copies as generated, so the originals are the only place to edit.

Rename: the display name is GGG's FriendOrFoe and the folder, saved variable, frame names, commands and menu text all changed (`/foe`, `/friendorfoe`). The module keeps `/fb` and `/friendbook` for habit while the old addon is not running. The old data (`friends`, `dislikes` and the first-read flag) is copied once from `FriendBookDB`, which is listed as a saved variable of both new versions so it loads while FriendBook is switched off, and is never changed. Each version stays off with a message when the old FriendBook addon is running, and the module also stays off when the standalone addon is, because two copies would add two right-click entries and two sets of alerts. The module keeps its data in its own settings table. The old FriendBook folder in the game was left as it was.

Correction to D-042 (2026-11-29): listing `FriendBookDB` as a saved variable of another addon does not load it. The game reads a saved variable only from the file of the addon that owns it, so the data was never imported and a plain `/foe` showed only the characters scanned that session. The import now runs while FriendBook is loaded: both versions merge FriendBook's friends and dislikes into their own saved data first, then stay off with a message until FriendBook is switched off. The merge keeps anything already saved. The `.toc` entries for `FriendBookDB` were removed. The same flaw is in the Bags module's BagBuddy import (D-037), which is not fixed yet.

Correction to D-037 (2026-11-29): listing `BagBuddyDB` as a saved variable of this addon did not load it, because the game reads a saved variable only from the file of the addon that owns it. The import never ran. It now runs in a session where BagBuddy is loaded and merges into the module's own settings, then the module stays off until BagBuddy is switched off, as with FriendOrFoe (D-042). The `.toc` entry was removed.

## D-043 FriendOrFoe lives in the game's Friends window, as our own frames attached to it

The human wants the friends side inside Blizzard's Friends window, not in a window of its own. Nothing of the game's window is edited or replaced (INV-02). A button and a popup, both our own frames that are children of `FriendsFrame`, are attached to it, so they show and hide with it and cannot taint it. A new tab in its tab system was not used because adding tabs to Blizzard's frame is the likeliest way to taint it. The button hangs off the right edge so it covers nothing, and its place is a first guess to adjust after a screenshot. The popup shows only character names (class coloured) with the detail in a tooltip. The old friend window, with its search box and the BattleTag and level columns, was removed at the human's request. The Foes side will be a separate window modelled on the game's Friends window with its own menu option, built after the human sends a screenshot to copy, and the old dislike list window stays until then.

## D-044 The Foes window copies the game's Ignore List window, opened from a new entry in the Friends window's menu

From the human's screenshot and the game's own source: the menu button at the top of the Friends window (ContactsMenu) holds Broadcast and Ignore List, and the Ignore List window is a framed window of 273 by 292 anchored to the right edge of the Friends window, with the portrait and top streaks hidden, an inset, the game's scroll list and minimal scroll bar, and a red button at the bottom. `Foes.lua` adds a Foes entry to that menu with `Menu.ModifyMenu("CONTACTS_MENU")` (the same mechanism as the right-click entry) and opens a window made the same way by `SideWindow.lua`, which is also used for the Characters list. Our windows are children of the Friends window, they close the Ignore List window when they open and close when it opens, and nothing of the game's code is changed. The old dislike list window was removed as the human asked, and the small reason window stays because the game has nothing to enter a reason with. The Characters button moved from the right edge to the bottom bar beside Add New Friend, because the right edge holds the game's side tabs. The Friends tab's page is used as its parent so it only shows on that tab.

Correction to D-043 and D-044 (2026-11-29): the reference source describes two Friends windows, and this client shows the newer Social UI, `SocialUIFrame` (Blizzard_SocialUI), not `FriendsFrame`. I had read only `FriendsFrame`, so the button, the windows and the menu entry attached to a frame that stays hidden and the menu tag was wrong. The Social UI's Friends tab page is `SocialUIFrame.FriendsList` (its Add New Friend button is `.ActionButton`), its side windows such as the Ignore List are anchored `TOPLEFT` to its `TOPRIGHT` at x 45 and are 320 wide, one side window is open at a time (`ShowSideWindow`, `HideActiveSideWindow`), and the hamburger menu's tag is `MENU_SOCIAL_UI_BATTLE_NET_BAR`. FriendOrFoe now attaches to `SocialUIFrame` and falls back to `FriendsFrame` only on a client without the Social UI. Closing the Ignore List from our window uses the Social UI's own `HideActiveSideWindow` inside a pcall, so its record of the open side window stays right, and the reverse is a plain post-hook on the Ignore List window's show. Lesson: confirm which frame the client really shows (`/foe debug` lists the visible friends frames) before attaching to it.

Addendum to D-043 (2026-11-29): the human meant a button on each friend's row that lists only that friend's alts, not one button for everyone's. Each Battle.net friend row with at least one saved character gets a small Alts button, added from the friends list's `OnInitializedFrame` callback (the game documents it as for addons), as a child of the row, anchored to the left of the game icon. Rows are reused by the scroll list, so the button is made once per row and its friend is set every time the row is prepared, and it is hidden when no characters are known. Clicking it again closes the window. The window shows the friend's name in its title, has a Show all button, and `/foe` still lists everyone's.

## D-045 Foe alerts are a clickable bar like the Huntmaster rare scanner, found from nameplates, chat and system messages

The human wants notifications for several things a foe does. The Huntmaster rare scanner was the model: detect from nameplates, mouseover and target, show a bar with a sound, and make the bar the one real click the game needs to target. Its design points were kept: a plain wrapper frame that can show and hide in combat holding a protected button that stays shown, the macro written only out of combat, an in-combat queue, a cooldown for each foe after a bar is dismissed, the Master sound channel, and every unit and chat read checked for secret values. Detection is by name, as `Name-Realm`, from `UnitName` on nameplates, the target and the mouseover, from chat authors (`CHAT_MSG_SAY`, `CHAT_MSG_YELL`, `CHAT_MSG_WHISPER`, `CHAT_MSG_CHANNEL_JOIN`), and from the guild join system message. The combat log is not used because it is protected on this client. There are no map positions for other players, so "near" means their nameplate is up. Foes the bar can target are those seen, or heard in /say or /yell. The others (guild, channel, whisper, group) show a bar without a click. The old red screen text was dropped, because the bar says the same thing. Settings are `FOE.db.alerts` (all on by default), changed with `/foe alerts <name> on|off`, and the bar position is `FOE.db.noticePoint`.

Correction to D-045 (2026-11-29): the Huntmaster design note that a plain wrapper frame holding a protected button is free to show and hide in combat is wrong when the button is anchored to the wrapper. The game then treats the wrapper as protected too, and a bar's `Hide()` was blocked and logged when its timer ran out in combat. The bars keep the protected button as a child but anchor it to the screen, and its place is set from the saved position out of combat. The addon now handles dragging the bars itself (a plain `OnUpdate` that moves the container and re-lays the buttons), and the container is no longer movable by the game.

Addendum to D-042 (2026-11-29): adding foes from chat. Right-clicking a name in chat calls the game's `FriendsFrame_ShowDropdown`, which opens the `FRIEND` menu with a context holding the name (maybe as "Name-Realm"), a chat line ID and no unit. The right-click entry now handles that: it splits a realm off the name, takes the class and realm from the sender of that chat line, ignores Battle.net friend menus, and is added to every menu in `UnitPopupMenus` whose name looks player-related (skipping `BN_`, glue, self, pet, Discord and recruit-a-friend menus), so whichever menu the client uses for a chat name is covered. A second route is `/foe dislike` followed by a Shift + click on a chat name, which fills the name in, and with no name it uses the target.

## D-046 Track module: a typed list of names, scanned for the way foes are, with its own bars

The human wants a window to type the name of a monster or person into a list, and the same scanning as the foe module to find them. "Add them to the list" was read as: the list records each find, so every row shows when and where that name was last seen and how many times it was found, and a find also raises an alert bar. The scanner copies the foe scanner's methods (nameplate, mouseover and target by name, with secret-value guards, a rescan after combat, no combat log) and adds a tracked monster's say and yell, since a monster speaking nearby is a useful sign. A dead monster does not alert. A tracked name typed as "Name" matches on any realm, and "Name-Realm" only on that realm. The module has its own bars and does not depend on the FriendOrFoe module, so it works with that off: blue with a TRACK label, a different sound (the ready check where the client has it), the corrected click button design (anchored to the screen, see D-045), and a default place beside the foe bars (right of centre) so the two do not overlap. The window is the game's framed window with its scroll list, is movable, remembers its place and closes with Escape and in combat. The list is saved in the module's settings.

Addendum to D-046 (2026-11-29): tracking from quests. The human wants a quest that needs a specific monster killed to put that monster on the list. "Specific" was taken to mean a kill objective with a required count of one, as in "Foreman Marcrid slain: 0/1", because a generic objective such as eight of a common monster would raise a bar every time one of them shows up. There is a switch for all kill objectives. The list follows the quest log: a name is added when a quest needs it and taken off when the objective is finished or the quest is gone, but only names added this way (marked `source = "quest"`), never one typed by hand. A name the human removes from a quest stays off for that quest (`questIgnored`) until they press From quests, which means they want it again. Nothing is taken off while the quest log reads empty, because it is empty for a moment after logging in. The scanning and the bars are unchanged.

## D-047 One settings window for the whole manager, with controls that call each module's own commands

The human wants a single configuration frame for everything in the manager and a minimap button for it that OneForAll's tray can gather. The SDD (SCP-25) had left a settings window for later, and the human has now asked for it, so it is built and the SDD is not edited. The window lives in `Config/` and is not a module, so it cannot be switched off. Each section is defined in one file (`Panels.lua`) that looks up its module when the section is first opened, so no module file had to change and load order does not matter. A control either writes a setting that the module reads while it runs (for example the pet alerts, the ammo counts and the Track and foe alert switches), or runs the module's own `/ggg` command when that command is what applies the change properly (the layout boxes, the dead zone, the nameplate bar, the layer probe), so each module stays the one place that knows how to apply its own setting. A setting that applies only when the game starts (module on and off, hiding the game's frames) shows a reload banner with a Reload UI button. The window avoids sliders and drop-downs, so it needs only the check button, edit box and push button templates, and the checkbox is made from the game's check box textures. It is not protected, closes with Escape and in combat, remembers its place and last section, and has a Reload UI button. The minimap button copies LibDBIcon's size, layers and border, is parented to the minimap and is named `LibDBIcon10_GGGUIManager`, because OneForAll's collector gathers any minimap child with a name starting `LibDBIcon10_`, whatever its size. Its angle and hidden state are saved in `config.minimap`. Recommended SDD change: a Settings section and a Minimap section, and an update to SCP-25.

## D-048 The experience bar is the name area of the Cluster player frame

The human wants the experience bar in the cluster, growing from left to right in the area that shows the character name, with the level there too. The shared unit frame helper takes an `experience` option, used only for the player. It adds the bar behind the name in the name band (a rested bar under an earned bar, both status bars) and moves the name onto a frame above them, because a child bar would otherwise draw over the parent's text. The level is shown as text at the right end of the band. At the highest level, or with experience gain turned off, the bars hide and the name stays on the dark band. The values are passed straight to the bars (CLU-12), and only readable numbers are used for the rested part and the tooltip. The tooltip is on the whole frame, so the frame keeps its clicks (the bars do not take the mouse). The `experience` setting of Cluster turns it off and on live from the settings window. The game's own experience bar is not hidden by this, because the game's status tracking bars also hold the reputation and honor bars and hiding them together is a separate choice for the human. Recommended SDD change: add the bar to CLU-06.

Addendum to D-048 (2026-11-30): the human asked for the game's own experience bar to be hidden. Looking at the game's status tracking code, the experience bar is one of several bars (reputation, honor, artifact, azerite and house favor are the others) that `StatusTrackingBarManager` assigns to `MainStatusTrackingBarContainer` and `SecondaryStatusTrackingBarContainer` by priority. Hiding the manager would hide reputation and honor too, so only the experience bar, found as `container.bars[StatusTrackingBarInfo.BarsEnum.Experience]`, is hidden. The manager shows a bar into a container whenever it chooses, so a post-hook on that bar's `OnShow` hides it again, which changes none of the game's code (INV-02). The hide follows the Cluster `experience` setting and not `hideDefaults`, because the human asked for it directly and D-012 keeps the other default frames visible until hiding is turned on. Turning the Cluster bar off shows the game's bar again when the game has it assigned.

Second addendum to D-048 (2026-11-30): hiding the bar frame alone left the thin bar visible, because the frame and tick marks are a texture of the status tracking container (`BarFrameTexture`, `UI-HUD-ExperienceBar-Frame`). The container is hidden as well while its `shownBarIndex` is the experience bar, with a post-hook on its `OnShow` that hides it again. A reputation bar assigned to that container later shows normally, because the check is on what the container holds.

## D-049 Drawers are plain frames that hold tab windows

Lua has no containers, so a drawer is an ordinary unprotected frame anchored to the left or right screen edge. The tab buttons and the open tab's window are its children, and the slide moves the frame with an `OnUpdate` that runs only while it is sliding. Modules add a tab with `ns.Drawers:Register` and give a build function, so the drawers know nothing about their contents. A tab's window must not be a protected frame, because the slide shows and hides it and that is blocked in combat (D-045). The game's own objective tracker is not reparented, since moving a frame the game owns risks taint. Which side a tab is on is saved per tab id, and so is which tab each drawer showed and whether it was open.

## D-050 Chat panels read the chat events themselves

The replacement chat does not reuse or reparent the game's chat frames. It registers the `CHAT_MSG_` events on its own frame, turns each into a line and writes it into its own scrolling message windows, so there is no taint and the game's chat keeps working. Messages are sorted into groups, and a panel shows the groups ticked for it. Numbered channels are split by their base name into General, Trade, Local defense, Looking for group and other. A message whose text the game marks secret cannot be shown and is counted (`/ggg chat help` prints the count). The game's chat frames stay visible and typing still uses the game's own chat box, because hiding or replacing those means touching frames the game owns. Hiding them is a possible later step.

Addendum to D-050 (2026-11-30): the game's chat windows are now hidden by default. The chat box is a child of its window, so the window is not hidden. It is made transparent and click-through and held that way by a `SetAlpha` post-hook, and the box ignores the parent's alpha. No Blizzard function is replaced and nothing is reparented. Showing them again needs /reload.

## D-051 The pet database is copied data and always carries its credit

The pet data was read on 2026-11-30 from the public pages of Beastmaster (beastmaster.io/forever), which lists no terms for reusing it and credits Wowhead and Petopia as its own sources. It was read as a visitor sees the pages, scrolling each family page, and stored as compact rows in `Modules/Pets/Data.lua`, generated, never edited by hand. The credit is in the file header, in the window's header line, in the settings window and in `/ggg pets credits`. WoW cannot open a browser, so the address is shown in a read-only box to copy with Ctrl+C. The address is the family page of the chosen pet, or the site's Forever page. Per-pet page addresses are not stored, because the site's pet addresses contain a name part that was not kept. Because no terms were found, the data is kept for personal use: ask the site's owner before giving the addon to others. Updating the data means reading the site again.

Addendum to D-049 (2026-11-30): the drawers are full height and one width, so the tabs agree. A tab's window is given the whole drawer and lays itself out to fit, which replaces the width and height a tab used to ask for. Addendum to D-050: the game's chat box is re-anchored under the panels (a position change on a frame the game owns, but an unprotected one, set when the box shows), and the chat drawer opens by itself while the box is open.

## D-052 The objectives tab copies the game's tracker, it does not move it

The game's objective tracker holds protected quest item buttons, so reparenting it into a drawer would risk taint and blocked actions in combat (D-045). The tab is our own list built from `C_QuestLog` (the quest watch list, the quest objectives and completion) and redrawn when the quest events fire. The game's tracker is hidden outside combat and made see-through in combat, with an `OnShow` hook and a `SetAlpha` post-hook, like the chat windows (D-050). The cost is that the quest item buttons, which are part of the game's tracker, are not available while it is hidden. The setting `hideDefault` turns the hiding off.

## D-053 Zoning is a list of registered actions

Zoning does not hold rules of its own. Each action is registered with an id, a label, a run function and an optional undo, is switched on or off in the settings window, and runs once on a new zone with the zone, the zone before and the reason. This lets new actions be added as code without a rule editor, which is how the owner chose to work. The first action, `trackRares`, takes the rare beasts of the zone from the Pets data (rarity R) and puts them on the Track list with `source = zone`, so Zoning only ever takes off what it put there. The zone is read with `GetRealZoneText` so an instance counts as its own zone. The match to the data ignores a bracket note such as (Dungeon) and also accepts the part after a comma.

## D-054 Inventory is a separate module beside Bags

The Inventory tab reads the bags and groups every item into one area (quest, then junk by grey quality, then by item class), one button per stack, sorted by name per area. It does not replace the Bags module (the BagBuddy window, junk selling, pinned items, bank memory) yet. Bags stays as the working one and a back up until Inventory covers what it does. Item buttons are the game's own bag buttons moved between items, so they work out of combat only for use. Secure buttons for use in combat can be taken from Bags later. Area settings (shown, display, folded, sort) are kept per area so more options and sorts can be added without changing saved data.

## D-055 The camp buttons live in the Inventory tab

The Camp row left the Cluster (CLU-25 and SDD 7.3 placement are out of date). The Camp module keeps what it does, finding the hearthstone, sleeping bag, campsite objects, best food and best drink and giving each a secure use button, but its buttons are now children of a holder inside the Inventory window's scroll child, in an area called Camp at the top. The Inventory window tells Camp the button size and row length and anchors the holder, and Camp packs the shown buttons with no gaps and says when the count changes. Buttons are only moved, sized or changed out of combat, and the holder stays where it is if the window is redrawn in combat, with a redraw after combat. Items the camp buttons show are left out of the other inventory areas while the Camp area is on, so they are not listed twice. Food and drink stacks other than the best ones stay in Consumables. The Camp module no longer has any place to show without the Inventory module.

## D-056 The inventory has its own bag slots and the game's bag bar is hidden

The Bags area of the Inventory tab holds our own buttons for the backpack and each bag slot, using `PutItemInBag`, `PutItemInBackpack` and `PickupBagFromSlot`, so the game's own bag bar can be hidden. The game's buttons are not moved or reparented, because they are registered with the game's bag manager. The bar is hidden like the chat windows and the quest tracker (D-050, D-052): hidden at once and again from an `OnShow` hook. The keys that open the bags still work, and the Bags module still hooks the hidden buttons. The setting `hideBagBar` turns the hiding off.

## D-057 The combined bag window is kept closed with an attribute on the Bags toggler

The human wants the combined bag window closed by default, with a button in the Inventory tab that opens it, and the bag key should open the tab. Hiding the window from its own `OnShow` was unreliable, and the bag key then closed the tab without opening it. The Bags module already has a secure toggler button that the bag keys go through. Its `_onclick` snippet is replaced, out of combat, by one that checks the attribute `ggg-suppress` and then does the usual toggle without showing the window. A `PostClick` hook opens or closes the Inventory tab. The setting is `hideCombined` and the window stays reachable with the Combined bags button. The replacement is queued with `ns:AfterCombat` because setting an attribute on a secure frame is blocked in combat, which was seen at login as `ADDON_ACTION_BLOCKED` for `GGGUIManagerBagsToggle:SetAttribute()`.

## D-058 Inventory item buttons are secure macro buttons

Using an item from the Inventory tab by right-click went through the game's `UseContainerItem`, which is blocked for addon code (`ADDON_ACTION_FORBIDDEN`). Each item button is now a `SecureActionButtonTemplate` button with a `/use bag slot` macro. A `PreClick` hook sets the click to the game's own handler for the clicks that are not a use, which keeps pickup, splitting and item links working. While a spell is waiting for a target, `SpellCanTargetItem` switches the left click to a macro that targets the item. Moving or changing secure buttons is blocked in combat, so the tab is not redrawn in combat and the draw is done when combat ends (`waitingForCombat`). The cost is that the tab shows stale slots during a fight.

## D-059 Zoning drives the quest tracker, and Track keeps the monsters those quests want

The `trackQuests` action puts the quests of the zone on the game's quest tracker and takes the others off, without abandoning anything. A quest is of the zone when the quest log files it under the zone name or `C_QuestLog.GetQuestsOnMap` lists it for the map the player is on. The action then hands the set of quest IDs to the Track module (`Track.Quests.include`, not saved), and every kill objective of those quests counts, however many are needed. Track still owns the list. It only adds names with `source = quest` and only takes those off, so a name the human typed is never touched. Two things went wrong and were fixed. First, the human's client words kill objectives with the count first, for example `0/3 Mosh'Ogg Spellcrafter slain`, and the parser expected the count last, so no name was read. The parser now reads both and drops the lower case action word after the name. Second, at login the quest monsters were taken off and put back, because `include` was not set until Zoning ran. While `include` is empty, a monster a quest still wants stays on the list. Because plain `print` output was invisible with the game's chat hidden, Zoning now says how many monsters were wanted and added, and `/ggg zoning quests` reports every objective with the name read from it.

## D-060 Drawers wait for combat, and a drawer with protected tabs does not move in combat

The Inventory tab holds protected buttons, so the right drawer, which holds them, cannot be moved or re-anchored in combat. Moving it raised `ADDON_ACTION_BLOCKED` for `ClearAllPoints`. The Drawers module now pauses a slide that is under way in combat, and a request to open, close, toggle, move or pin a tab is queued with `ns:AfterCombat` and done when combat ends. It prints one line saying so. The rule is recorded as INV-14.

Test status (2026-12-03): the human reported the drawers work as intended, in general. Waiting for combat to end was not tested on its own.

## D-061 Chat has five panels, and panels can be folded, reordered and copied

The Chat tab holds five panels, Chat, Channels, Local, Loot and system, and Whispers. Whispers hold game whispers and Battle.net whispers. A Battle.net name is shown in light blue with no link, because the game's player link would whisper the wrong person. Each panel can be folded to its header with a count of the lines that came in meanwhile, moved up or down, and resized by dragging the boundary. The order, the sizes and the folded state are saved. The game's scrolling message window cannot select text, so a Copy button opens a window with the panel's lines as plain text, colours and links removed, all selected. Lines of the kind the game shows in the middle of the screen (`UI_INFO_MESSAGE` and `UI_ERROR_MESSAGE`, such as quest accepted and quest log full) are a group of their own, game notices, and are listened for apart from the chat events. A print from any addon is copied into the system group, because it would otherwise go to the hidden game chat window.

Test status (2026-12-03): the Copy button and window are confirmed. The Local and Whispers panels, folding, reordering and the notices group are NOT TESTED.

## D-062 The Tracking tab shows a viewing panel, and rare beasts are described from Beastmaster

Clicking a name in the Tracking tab shows it in a panel that takes the bottom third of the tab (`Track/Info.lua`). The left of the panel is a 3D model, turned by dragging, and the right is the details. A first version was a separate popup, and the human wanted it inside the tab. Rare beasts of the zone, and beasts added for pet skills, are described from the Beastmaster data held by the Pets module (D-051), which also gives the NPC ID for the model. Other names are described from Questie's database where Questie is installed, read through the global `LibQuestieDB` (name to ID with `Npc.IdsByName`, then the fields), and from the unit itself when it is the target. Nothing is written to Questie. The list is also split into areas by source, each with a header that folds. A name that was typed in stays in Other. Typing a name that is already on the list as a quest, zone or pet skill name does not turn it into a typed one, so Zoning can still take it off when the zone is left.

Test status (2026-12-03): the info panel is confirmed for rare beasts. Other names (Questie data) are NOT TESTED.

## D-063 Drawer tabs can be pinned (the minimap shift was removed)

A small P beside each tab button, or a right-click on the button, pins the tab. A pinned tab has a drawer of its own, always open, and the pinned tabs stack inwards from the screen edge in the order they were pinned. The ordinary drawer and the tab buttons sit just inside the last pinned one. Clicking a pinned tab, or a key that toggles it, does nothing, and unpinning closes it. Pins are saved per side. A second addition moved the minimap in from the right edge so the drawer would not cover it. It did not move in the game, and on 2026-12-03 the human asked for the code to be removed, so it is gone and the setting `minimap` and the command `/ggg drawers minimap` with it. The minimap stays where the game puts it. A later version may try again.

Test status (2026-12-03): the drawers were reported working in general. Pinning on its own is NOT TESTED.

## D-064 A layer swap needs a host, not a call

This decision belongs with D-065 below and records what was measured. `C_PlayerInteractionManager.ShardTransferConfirm` called with no warning showing returned success and the layer did not change. The LayerSwap addon, read on 2026-12-02, states how a swap works on this client: a player changes layer by joining the group of someone who stands on another layer, and a host answers a request in a chat channel with an invite. The server part of a creature's ID is the layer. The number after it is private to each creature since game build 71037, so it says nothing about the layer.

Test status (2026-12-03): the swap did nothing when the human tried it. See D-068.

## D-065 The swap command hands the work to the game's warning or to LayerSwap

`/ggg layers swap` does one of two things, only because it was typed, and never in combat. While the game's layer warning is showing it presses Refresh Now (`ShardTransferConfirm`). Otherwise it runs LayerSwap's slash handler, the same as `/ls swap`, and says so if LayerSwap is not loaded. In both cases it reads the layer from a creature in view before the call, watches for a minute and says whether the layer changed and whether the game's `SHARD_TRANSFER` event fired. This replaces the old rule LAY-06, which forbade calling `ShardTransferConfirm` at all.

Test status (2026-12-03): NOT WORKING as reported by the human, and the rework has not been tried since. See D-068.

## D-066 The pet skills a hunter knows are read from three places and saved

The game has no single call for the pet abilities a hunter has learned. The Pets module reads the spell book, the spell book of the pet that is out and the Beast Training window each time it opens, keeps the highest rank seen for each ability and saves it (`Pets.db.skills`). The abilities are the ones named in the Beastmaster data, and its speed notes (faster attack, slower attack) are not abilities. The Zoning action `trackPetSkills` adds, for each missing ability or rank, up to two beasts of the zone that can be tamed at the hunter's level, preferring beasts that teach several and then those nearest the hunter's level. It is off by default because what can be read is unconfirmed. Until something has been read it says so and adds nothing, so a failed read never adds every beast.

Test status (2026-12-03): NOT TESTED, including how the pet skills are read.

## D-067 Ammo and Bags are pinned in a footer of the Inventory tab

The Ammo and Bags areas sit in a strip along the bottom of the tab, outside the scrolling list, Ammo above Bags. The scrolling list ends above the strip, and the strip grows with its content. A scroll child clips its children, so the pinned areas have their own parent frames inside the strip and the item buttons are re-parented to them as they are drawn. The Draw loop lays the pinned areas out with a second running offset and swaps it with the first while it works on one. The tab icon in the drawer shows the free slot count (`Drawers:SetBadge`) over the bag icon.

Test status (2026-12-03): NOT TESTED as a footer. The tab icon and the money colours were confirmed.

## D-068 The swap and party commands report why they do nothing

LayerSwap's `/ls swap` returns without a word in chat in two cases: you are in a group, or it has not read your layer yet (it needs a creature to read, and the saved log of the human's session shows "no creature in view" and an unknown layer). It only puts a notice on its own panel. `/ggg layers swap` now stops with a message when you are in a group, tells you to target or mouse over an NPC when it has no creature to read, and prints LayerSwap's `/ls status` line a second after asking.

The party label in the Objectives tab did not show for a human in a party. The code reads `C_QuestLog.IsUnitOnQuest`, which only knows a member's quest log after that member's client has shared it. `/ggg objectives party` prints, for each member, how many of your quests the game says they share, by the new call and by the older global, so the cause can be told apart: the game sharing nothing, or the window not drawing the label.

Test status (2026-12-03): both are NOT TESTED.

## D-069 The Meters module reads the game's damage meter and replaces its frame

The Meters module is one tab of the left drawer with the damage meter above and a threat list below, and a divider between them that is dragged (the split is saved). The damage part reads `C_DamageMeter.GetCombatSessionFromType` for the type and session picked, and the game's own Damage Meter frame (`DamageMeter`) is hidden while the module runs, outside combat at once and in combat by making it see-through and hiding it when the fight ends, the same way as the quest tracker in Objectives. The game's meter has to stay switched on in its options, because that is what records the data, so the empty state says so.

In combat the game gives addons its damage numbers, and for some sources the names, as secret values. They are passed to status bars and text and never compared or added, and every call that touches them is wrapped in `pcall`. That is why there is no percent of total on the damage rows.

The threat part carries over the basic parts of ForeverThreat only: the ranked list for your target with class colours, percent, tank marker and you highlighted, and an aggro warning with a sound when another member held aggro and you now do (a first pull is silent). Target or focus choice, the gap to the tank and the other ForeverThreat features were left out on purpose. ForeverThreat is not disabled or hidden. Turn its window off to avoid showing both.

Test status (2026-12-03): NOT TESTED.

## D-070 In combat the bag key opens the combined bag window

The Inventory tab holds protected item buttons, so a drawer can't slide in combat (D-058, D-060) and the bag key used to queue the tab until the fight ended. That is too late when you need a potion or a bandage. The Bags module's combined window is a protected frame that the game's secure code can show in combat, and its buttons are laid out ahead of time. So the bag key's secure snippet now shows or hides that window when `PlayerInCombat()` is true, and only keeps it closed (to open the tab instead) outside combat.

A window opened in combat is marked as wanted, so it behaves as a normal window until it is closed, and then the bag key goes back to opening the tab. The tab does not queue up behind it. Other callers of the bag functions (the vendor window, other addons) and a click on the tab's own button still wait for combat to end.

Test status (2026-12-03): NOT TESTED.

## D-071 The Battle Report opens when combat starts, if the drawer may move

The Meters tab is called Battle Report and opens and switches to itself when combat starts. A drawer used to wait for the end of combat for every request (D-060), because a tab with protected buttons makes the drawer and its windows protected and addon code can't move them then. That rule is now checked frame by frame in combat: the drawer holder, the tab's window and the window it replaces are asked `IsProtected`, and the drawer moves in combat only when none of them is. The Battle Report asks with `OpenTab(id, true)`, which does nothing when the drawer can't move, because a tab that opens when the fight is over is no use. Everything else still waits for combat as before.

The case that stays blocked is the Objectives tab once it holds quest item buttons (secure buttons), and anything on the right drawer while the Inventory tab is built. Moving those buttons out of the drawer's frame family would lift that and was not done. After combat the tab stays open. `/ggg meters auto off` turns the behaviour off.

Test status (2026-12-03): NOT TESTED.

## D-072 A tracked name pops up at most once a minute

The Track alert bar for a monster used to stay quiet for 90 seconds after the bar was dismissed or ran out, and nothing limited a name that came back while its bar was still counted down. The limit is now one pop-up per name every 60 seconds, counted from when its bar appeared. Dismissing a bar or letting it run out adds no quiet time of its own. A bar that is already up is only kept alive while the monster is seen, so it can stay longer than a minute, and a new one can appear as soon as it is gone if 60 seconds have passed since the last. A name found in combat is queued as before and its 60 seconds start when its bar finally shows. The interval is a constant (`POPUP_INTERVAL` in `Bars.lua`) and has no setting.

Test status (2026-12-03): NOT TESTED.

## D-073 The screen is a 10 by 10 grid and modules reserve cells

The rebuild of the layout starts with a Layout service, and modules move into it one at a time afterwards. The rules come from the human (2026-12-02 and 2026-12-03): the screen is 10 columns by 10 rows, with cells named by column and row counted away from the middle with no zero. The 16 centre cells (-2,-2 to 2,2) hold nothing permanent, only messages that can be dismissed. The 20 cells around them (out to -3,-3 and 3,3) are tier 1, for what is needed at all times such as party frames, and a permanent component covers at most 25 percent of the world in each cell. The two outer columns on each side belong to the drawers, the full height, so a top and a bottom drawer meet and a full height drawer is a matching pair. The 6 remaining cells of each quadrant are free. Tier 1 components may also use free cells, the fewer the better.

Modules reserve cells for each component when they start, in load order. A reservation is any shape of whole cells that touch along their sides, a component can leave part of its cells empty, and no other component can use them. When the cells asked for are taken, in the centre, or in the drawer columns (held by Drawers), the reservation slides to the nearest free cells of the same shape and says so. Chosen by the human over refusing. Defaults live in the modules, and a saved override per component (`/ggg layout set`) replaces them, with no drag editor. The 25 percent rule is reported and not enforced. Positions follow the grid in screen units, so the cells scale with the screen.

This step adds the service, the overlay and a survey only. The survey measures whole frames of the known components against the grid, so what it reports is an upper limit. One known mismatch: a drawer is 380 pixels wide and its two columns are 510 pixels on a 2550 pixel screen. The moves are for later steps.

Test status (2026-12-03): NOT TESTED.

## D-074 The agreed layout is entered as reservations

The human and I worked out where each part goes (2026-12-03). The modules now reserve those cells when they start, and the frames stay where they are until later steps move them.

Drawers. One drawer per quadrant, 2 columns wide and 5 rows tall: top left (-5,5 to -4,1), bottom left (-5,-1 to -4,-5), top right (4,5 to 5,1) and bottom right (4,-1 to 5,-5). The tabs belong in these drawers: Battle Report top left, Chat bottom left, Objectives top right, and Inventory, Tracking and Pets bottom right. This replaces the two full height drawers, and Layout no longer reserves the drawer cells itself. A drawer that holds only Battle Report can always open in combat, because nothing in it is protected.

Cluster. Player in -1,-4 to -1,-5 with the Hunter widgets drawn inside it as a class part. Pet in 1,-4 to 1,-5. Action bars 1 and 2 in -2,-5 and bars 3 and 4 in 2,-5, each bar 4 columns by 3 rows of 28 pixel buttons (24 buttons share one 255 by 108 pixel cell). Target and target of target in -2,-4, and focus and focus target in 2,-4. The Cluster parts are not marked Tier 1, because the human put them in the free cells of the bottom quadrants on purpose.

Party. Four round frames, one each in -3,-2, -2,-3, 2,-3 and 3,-2. The whole U of nine cells (-3,-2, the row -3,-3 to 3,-3, and 3,-2) is reserved, and the other five cells are held for later use. A frame is about 60 by 85 pixels, near a fifth of a cell, so it keeps under the 25 percent rule.

Alerts. The cells -1,2 and 1,2 are the notification area, and may sit in the centre because alerts are temporary. Tracking bars, FriendOrFoe notices, the aggro alert and the dead zone warning all show there. The first alert takes the left cell, the second the right cell, the third the left cell again and pushes the first one down a row, and so on without a limit on rows. An alert that has been pushed down fades out after at most 30 seconds.

Exceptions. Components that open on demand (the combined bag window and its lists, Config, the chat editor and copy window, the zone quests dialog, the dislike dialog) and the Hunter nameplate bar, which follows the target, are not held to the cell rules. Camp is part of the Inventory tab and needs no cell.

What this step does. Modules record these in the Layout service, and `/ggg layout list` shows them. Moving the frames into the cells, the four drawers, the alert stack and the smaller action bars are separate steps. Two things to settle then: a drawer is 380 pixels wide and its two columns are 510, and the Battle Report and Objectives tabs may be taller than a 540 pixel quadrant drawer.

Test status (2026-12-03): NOT TESTED.

## D-075 The Cluster is placed from its reserved cells

The Cluster used to be one block at the bottom centre. Now it reserves its six cells in Init, before its parts are built, and every area takes its rectangle from the cell it was given. The container became the whole screen, so each part still places itself with an offset from the container's top left, and the Hunter widgets, which place themselves from the player and pet areas, needed no changes.

The action bars are 12 buttons each, and two bars share one cell. They are 4 columns by 3 rows now, and the button size is the largest that fits the cell width (28 pixels on a 2550 pixel screen), so another resolution gets another size. The player and pet areas have 24 more pixels of height than before, so the Hunter widgets have room to spare. The target frames take 64 pixels of the 108 pixel cell, two to a cell, along the bottom next to the bars.

Two things were kept so nothing else broke. The old block layout is still used when the Layout module is off. The Party frames still place themselves from the old target strip, which is recreated at its old size and place for them, until their own step moves them into the cells.

Test status (2026-12-03): NOT TESTED.

## D-076 Four drawers, one per quadrant

The Drawers module now makes four drawers, one for each quadrant, each reserving two columns and five rows in the Layout service. The drawer itself is one and a half columns wide and five rows tall, 382 by 540 pixels on a 2550 by 1080 screen, which is close to the old 380 pixel width, and the half column beside it stays empty. The windows fit whatever size they are given. A drawer slides out sideways from its screen edge, and it has its own open tab, its own pins and its own saved state.

A tab registers with a `quadrant` (top-left, top-right, bottom-left or bottom-right). Battle Report is top left, Chat bottom left, Objectives top right, and Inventory, Tracking and Pets bottom right. A tab that only gives `side` goes to the top drawer of that side. The player can move a tab with `/ggg drawers move <tab> <quadrant>`, and the settings panel moves it to the next quadrant in turn.

The tab buttons stay on the drawer's inner edge. In a top drawer they start 240 pixels below the top of the screen, clear of the minimap and the buffs. In a bottom drawer they start 8 pixels below the top of the drawer. A pinned tab stacks inward inside its own quadrant.

The old saved sides, pins and moves are dropped once, because they were keyed by left and right. A tab that wants a full height drawer, by matching a top and a bottom drawer, is not part of this step.

Test status (2026-12-03): NOT TESTED.

## D-077 The party frames sit in their cells

Party member 1 is in -3,-2, member 2 in -2,-3, member 3 in 2,-3 and member 4 in 3,-2. Each member is the round frame of 60 pixels with its name below and up to three debuff icons above, about 90 pixels tall, and it is centred in its 255 by 108 pixel cell, so a frame covers about a fifth of a cell. The module reserves the whole U of nine cells in Init, before the frames are built, and the five cells without a frame are held for later use.

The curved arc and the old target strip that the Cluster kept for it (D-075) are gone from the layout. They are still used when the Layout module is off. A saved override for the `party` reservation changes the reserved cells but not the cell of each frame, which is fixed in the code for now.

Test status (2026-12-03): NOT TESTED.

## D-078 Alerts show in a stack in the notification area

The tracking bars, the friend or foe notice bars, the aggro warning and the dead zone warning no longer have places of their own. They all show in the notification area of the layout, the cells -1,2 and 1,2, in a stack that grows downward into the centre, which allows temporary messages (D-074). The Alerts service in `Modules/Layout/Alerts.lua` places them. There are two columns, one for each cell. The first alert takes the left column, the second the right, the third the left again and pushes the first one down a row, and so on without a limit on rows. An alert that has been pushed down lasts at most 30 seconds more. One that was never pushed stays until its owner removes it.

The bars are 247 pixels wide now, the width of a column, where they were 330. The tracking bars and the notice bars have protected click buttons, which the game won't let addon code move in combat. So a bar that arrives in combat always waits for the end of combat (before, a bar whose macro was already right could show), and in combat nothing is pushed down in a column that holds a bar. A new alert goes below it, and the stack settles when combat ends. The bars can no longer be dragged and the dead zone box can no longer be moved, because the stack decides where they go.

The dead zone warning shows when you enter the dead zone. If it was pushed down and ran out while you are still in it, it comes back the next time you enter it.

Test status (2026-12-03): NOT TESTED.

## D-079 The Ammo and Bags areas of the Inventory tab are smaller

These two areas are pinned to the bottom of the tab, outside the scrolling list, so everything they take is lost to the list. Their icons are 24 pixels now where they were 34, set once and still changeable in the settings window. Their title bars are 18 pixels tall where other areas have 22, and the spacing between them and around them is 4 pixels where it was 8.

Test status (2026-12-03): NOT TESTED.

## D-080 Clicking a Track bar runs a macro the player writes

The click button of a bar is a secure macro button, so the text can only be written out of combat. The macro is `/targetexact <name>` first, then the player's own lines (`Track.db.clickMacro`, empty by default, so nothing changes until it is set), with `{name}` replaced by the monster's name. The game limits a macro to 255 characters, so the text box stops there. It is edited in the Track panel (a new `View:Text` box) or with `/ggg track macro`. A change is written to the bars that are up at once, or when combat ends.

Test status (2026-12-03): NOT TESTED.

## D-081 Gathering is a base module and Fishing extends it

Gathering owns the events, the saved log and the window, and keeps a list of kinds (Herbs, Ore, Skins). Fishing registers one more kind with its own spell ids, a longer window for the catch to follow the cast, a line of statistics and a rule that groups gray items into one line. The two modules talk through `Gathering:RegisterKind` and `Gathering:Listen`. A cast is found with `UNIT_SPELLCAST_SENT` and the loot after it from the loot line in the chat, so only what comes in from a gathering cast is counted.

The alert for a node is limited by the game: the minimap tracking blips and nodes out of sight cannot be read by an addon. The alert works on the item that comes in and on the tooltip of a node under the mouse, both against a watch list the player types. Prices from Mastercraft were left out of the first version, because the shape of its saved prices was not looked at.

Each character chooses the kinds it counts (`/ggg gather herbalism off`, or the Gathering panel), kept per character in the module's saved settings, because the settings of the manager are shared by the whole account and a hunter who only fishes should not lose the other characters' counts. A kind that is off is not counted, has no button in the window and raises no alerts.

Test status (2026-12-04): NOT TESTED.

## D-082 The Ammo and Bags areas are buttons that open child windows

The two pinned areas took a strip of the Inventory tab even when you were not using them, and D-079 only made the strip smaller. Now each is a single bar that opens its items in a child window of the inventory window, so the tab keeps all its height for the lists. A child window is a child frame of the inventory window, so it closes with it, and it sits against the side that faces the middle of the screen. Opening and closing it is allowed in combat, since it is a plain frame, but a change of what the ammo buttons show still waits for combat to end. The fold of these two areas no longer applies, and the open or closed state is not saved.

Test status (2026-12-04): NOT TESTED.

## D-083 The minimap follows the top right drawer

The first try (D-063) set a point on the minimap cluster and the game moved it back. The cluster is an Edit Mode system frame, and while it counts as being in its default position the right managed frame container owns its anchors. So the second try does what Edit Mode does when the player drags it: it sets `ignoreFramePositionManager`, removes the cluster from the container and parents it to UIParent. It then anchors the cluster's top right corner to the top left corner of the top right drawer, so it moves with the slide and nothing has to be updated each frame. The base versions of `SetPoint` and `ClearAllPoints` are used so Edit Mode keeps no record of the move. Hooks on the cluster's `ApplySystemAnchor` and `UpdateSystem` move it again when Edit Mode applies a layout, and it is placed again 3 seconds after login. OneForAll's button collector is anchored to the screen, so it is hung on the same drawer edge at the offset it had from the screen's top right corner when first seen (its own drag-to-move no longer applies). `/ggg drawers minimap off` stops it, and the game's own place comes back after /reload. If it still does not move, the first thing to check is whether those two hooked functions exist in the Forever client.

Test status (2026-12-06): NOT TESTED.
