# Voice lines

Every line a character says comes from `stories.gd`. When a line is shown, the game
looks for a recorded audio file for it and plays it if it exists. Lines with no
recording are still shown as text, so you can add voices a few at a time.

## Where to put the files

```
voices/story_<number>/<character>_<line>.ogg
```

- `<character>` is the character's name in lower case with `_` for spaces:
  `butcher`, `school_master`, `leatherworker` ...
- `<line>` is one of:
  - `greeting` – first thing a suspect says when you talk to them
  - `op1` – answer to "What was your business with the victim?"
  - `op2` – answer to "Where were you last night?"
  - `op3` – answer to "Who do you think did it?"
  - `lead` – said straight after `op3`: where the suspect tells you to look next
  - `farewell` – when you say goodbye
  - `ending` – when you accuse them
  - `line` – the single line a non-suspect villager says in that story
- `.ogg`, `.wav` and `.mp3` all work.

Example: the Butcher's alibi in story 1 is `voices/story_1/butcher_op2.ogg`.

## Full list

`voice_script.csv` lists every file name together with the text to read.
Regenerate it after editing `stories.gd`:

```
Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tools/export_voice_script.gd
```
