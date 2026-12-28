# The interface

Decides what the controls of the APC64 mean for the SEQTRAK. How to play it is in the [user manual](../MANUAL.md), and the rules it follows are in the [main README](../README.md#the-rules-of-the-interface).

    u = Surface(x, apc, { |channel, note, velocity| ... });    // a Seqtrak, an APC64, and a function that plays notes

| Class | What it does |
|---|---|
| `Surface` | Everything you touch and see: buttons, pads, strips, lights and display |
| `Sections` | Sections, moments, loops, repeats, sequences, launches and glides, and the import of scenes |
| `States` | Saves and restores the sound of a project |
| `Movements` | Records how settings are moved and repeats that |
| `Swipe` | How a strip responds to a finger: the curve, and the stop in the middle |
| `Patterns` | Clears, brings back, copies and doubles patterns |
| `Master` | The strips of the master and VJ channel, its mute, solo and reset |
| `MasterPunches`, `PagePunches` | The punch-ins on the right and left half of the row |
| `Looks` | The six pads of the VJ column: pads and ranges for the visuals, solo, and which of their pads are on |
| `Macros` | Eight strips for the sounds in `data/sounds.tsv`, and their Boost. The rules are in `data/tags.tsv`, both made by `tools/sounds.py` |
| `Boost` | Strip 8 of Channel Strip on the drums |
| `SoundStrips` | What Macros and Boost share: rest at a new sound, and wait until its values are known |
| `Groups` | Strip 8 for all drums or all synths |
| `NoteRepeat` | Repeats held drum pads in time |
| `Meter` | The level of the mix as a column of pads |
| `Layers`, `Mover` | Who decides a setting, and moving it over time |

## Who decides a setting

`Layers` keeps the values that want the same setting on top of each other:

1. **At the bottom, the normal value.** Strips, launches and glides change it. Moments and saved states only store this one.
2. **Above it, a recorded movement.**
3. **On top, whatever is held:** a finger on a strip with a movement, a mute button, a drum pad, a punch-in. The latest one wins.

When something held ends, the value below comes back.

Instead of a value, a function can be held. It gets the value below and returns its own, so macros add to whatever is underneath.

## Good to know

- **Time** is counted in ticks of the SEQTRAK's clock, 96 per bar. Lengths of moments are in steps, 16 per bar.
- **Launches are sent about 40 ms early,** because the SEQTRAK decides on its next pattern shortly before the first note.
- **At most eight settings move per tick,** so notes aren't held up.
- **Lost messages:** a held setting is read back when it ends, and sent again up to four times.
- **Don't remove entries from the front of a long `List`.** SuperCollider can lose others then. Use `SeqtrakQueue`, or build a new list.
- **Long tests with large text files can crash SuperCollider 3.13.** It happened while 500 sounds were compared in one go, also without the macros. Split them into runs of ten sounds.
- **Use `try` and `protect` only around short code.** If an error happens deep in nested functions inside one, SuperCollider 3.13 takes all memory. In `Seqtrak`, only sending is in a `try`.
- **SuperCollider runs no `ShutDown` functions when it is stopped by a signal.** Send `/superglue/stop` from the same computer first: superglue gives the SEQTRAK back what it holds, for example Boost, and then ends by itself.
- **A project has 13,000 settings.** Whatever goes through all of them has to do it in small parts, see `Seqtrak.sift`. A part that takes longer than its pause has to count the pause from now, or the whole program gets later and later and the clock loses ticks.

## Tests

    mother/tests/run                          # simulated devices
    LIMIT=90 mother/tests/run loops.scd       # one of the other files, with a time limit in seconds
    mother/tests/run device.scd               # the real ones

A run ends with 0 only if everything passed.

`mother/stress/` measures limits on the real SEQTRAK, for example `BPM=300 mother/stress/run tempo.scd`. It writes to empty patterns: make a backup with `backup.scd` first, and put everything back with `restore.scd`.

`loops` sections, saving and project changes, `movements`, `patterns`, `edits` what may not happen while a pattern is edited or a project changes, `stop`, `punches`, `master`, `meter`, `groups`, `looks`, `macros`, `boost`, `swipes` how a strip responds. `values.scd` prints every strip page with the values of the real SEQTRAK.
