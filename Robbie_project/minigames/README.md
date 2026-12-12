# Clue minigames

Every clue plays a minigame before it goes into the inventory. If a clue has no
minigame yet, the player just gets the clue, so minigames can be added one at a time.

## Adding a minigame

1. Make a scene and save it as `minigames/<clue id>.tscn`, e.g. `minigames/cleaver.tscn`.
   (Or set `"minigame": "res://some/other/path.tscn"` on the clue in `stories.gd`.)
2. Its root node script needs:
   ```gdscript
   signal finished(won: bool)   # emit once: true = clue found, false = player failed
   var clue: Dictionary         # optional - the game fills this in (name, desc, ...)
   ```
3. That's it. The game adds the scene on a CanvasLayer above everything, freezes the
   detective while it runs, and removes it after `finished` is emitted.
   If the player loses they can walk up and try again.

The game does not handle any input while a minigame is open, so the minigame handles its own
keys and mouse. Use a Control root (full screen) or a Node2D drawn in screen space.

`minigame_example.tscn` is a tiny working example (press E five times to win, Esc to give up).
To try it, copy it to `minigames/<clue id>.tscn` and set `FORCE_STORY` in `game_state.gd`
to that story.

## Pacing

clue, clue -> interrogate -> clue, clue -> accuse

- Clues 1 and 2 (decoys) can be found straight away.
- Clue 3 is a witness statement (a voice line, no minigame). Clue 4, the weapon, only
  appears after a suspect gives you the lead for it (ask them "Who do you think did it?").
- Accusing unlocks when all 4 are found.

## All clues

| Story | Victim / killer | Clue 1 (decoy) | Clue 2 (decoy) | Clue 3 (witness statement) | Clue 4 (weapon) |
|---|---|---|---|---|---|
| 1 | Blacksmith / Butcher | `awl` Leatherworker's Awl (The Inn) | `scalpel` Doctor's Scalpel (School house) | Talk to the Lumberer | `cleaver` Butcher's Cleaver (Butcher, Cold store) |
| 2 | Blacksmith / Baker | `boning_knife` Butcher's Boning Knife (The Inn) | `shears` Barber's Shears (Landlord) | Talk to the Landlord | `rolling_pin` Rolling Pin (Baker, Dough bin) |
| 3 | Blacksmith / Leatherworker | `bread_knife` Baker's Bread Knife (The Inn) | `syringe` Doctor's Syringe (School house) | Talk to the Landlord | `leather_knife` Leather Knife (Blacksmith, Scrap bucket) |
| 4 | Barman / Innkeeper | `hatchet` Lumberer's Hatchet (Lumberer) | `award` Best School Master Award (School house) | Talk to the Baker | `laundry_string` Laundry Bag String (The Inn, Tip jar) |
| 5 | Barman / Lumberer | `meat_hook` Butcher's Meat Hook (Butcher) | `baking_pan` Baker's Baking Pan (Baker) | Talk to the Innkeeper | `axe` Axe (The Inn, Firewood pile) |
| 6 | Barman / Blacksmith | `candlestick` Innkeeper's Candlestick (Landlord) | `attendance_book` Attendance Book (Doctor) | Talk to the Barber | `hammer` Hammer (The Inn, Tool box) |
| 7 | Doctor / School Master | `razor` Barber's Razor (The Inn) | `fire_poker` Innkeeper's Fire Poker (Landlord) | Talk to the Lumberer | `poison_flask` Flask of Poison (School house, Bookshelf) |
| 8 | Doctor / Barber | `broken_bottle` Broken Bottle (The Inn) | `leather_strap` Leather Strap (Landlord) | Talk to the Baker | `beard_knife` Beard Knife (Doctor, Medical waste bin) |
| 9 | Doctor / Barman | `saw` Lumberer's Saw (The Inn) | `tongs` Blacksmith's Tongs (Baker) | Talk to the Innkeeper | `wine_bottle` Heavy Wine Bottle (Doctor, Storage room) |
