# For the visualizer

Passes on what visuals need to follow the music, on the MIDI port "Midi Through". `VisualizerMIDI(seqtrakMIDI)` starts it.

| From superglue | Channel | Message |
|---|---|---|
| The SEQTRAK's notes, with velocity | 1 to 11, one per track | Notes |
| The five master effect knobs | 1, or the SEQTRAK's own | CC 102 to 106 |
| The eight VJ strips | 15 | CC 20 to 27 |
| The pads of a look: the 32 pads that stay on in Custom mode. A note and its end switch one on or off | 15 | Notes 16 to 47 |
| All pads off, then back to where the Shutter is | 15 | CC 27 at 127, then its value |
| Punch-ins, for as long as they are active | 15 | Notes 0 to 7 on the drum page, 8 to 15 on the other one |

| From the visualizer | Channel | Message |
|---|---|---|
| Bass, mids and highs | 15 | CC 31 to 33, before the level |
| Level, -48 to 0 dBFS | 15 | CC 30. 127 means that it clips |

- **Everything that is only for the visuals is on channel 15.**
- **The punch-ins' movements of the master knobs aren't passed on,** only their notes.
- **The level is shown** on MASTER's column of the synth page. Without a new value for a second, the meter disappears.
- **Nothing from the APC64 is passed on.** Its Custom mode reaches the visualizer through its own port, "APC64 Custom".

## Tests

    visualizer/tests/run
