# superglue

SuperCollider code that turns a Yamaha SEQTRAK, an AKAI APC64 and TouchOSC into one instrument for building and performing music. It runs on a small Armbian TV box, without a computer on stage.

These are tools I'm building for my own use, with a lot of help from Claude, Anthropic's AI model. It writes much of the code and tests it on my devices. Expect things to change, to fit my setup and to be missing. You're welcome to look around and borrow ideas.

## Goals

- **Play the SEQTRAK from the APC64:** start patterns and scenes, mix, and add punch-in effects from the pads and faders.
- **Go beyond 6 patterns per track:** keep a larger library on the box and write patterns into the SEQTRAK while it plays. The idea is four live patterns per track plus two buffers for new material.
- **Arrange a whole song:** 64 scenes, played by hand or followed automatically, with automation and rare events.
- **Edit sounds in depth from TouchOSC:** every documented parameter with real names and values, without any SysEx on the TouchOSC side.
- **Add to the SEQTRAK's sound:** SuperCollider plays along through its USB track.
- **Drive visuals:** send Pixilang what is happening in the music over MIDI.

## How it fits together

| Folder | Contents | Status |
|---|---|---|
| [`seqtrak/`](seqtrak/README.md) | Every documented SEQTRAK parameter over OSC, and its current state | works |
| [`apc64/`](apc64/README.md) | Every APC64 control, light and display line over OSC, in DAW mode | works |
| `visualizer/` | The SEQTRAK's notes and master effect CCs (102 to 106) for a visualizer, on the MIDI port "Midi Through" | works |
| `touchosc/` | TouchOSC pages | planned |
| `mother/` | What the controls mean: patterns, track selection, transport and strip pages on the APC64. Later the sequencer, state and mixer | started |

- **Device folders make no musical decisions.** They translate between a device and readable names. What a pad or a scene means is decided in `mother/`.
- **The SEQTRAK has the last word** on its own settings. The box knows the library and which pattern is loaded where.

## License

GPL-3.0, see [LICENSE](LICENSE). The SEQTRAK's parameter names and value lists come from Yamaha's documentation and are not covered by it. This project is not connected to Yamaha, AKAI, Hexler (TouchOSC) or Anthropic.
