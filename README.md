# superglue

SuperCollider code that turns a Yamaha SEQTRAK, an AKAI APC64 and TouchOSC into one instrument for building and performing music. It runs on a small Armbian TV box, without a computer on stage.

These are tools I'm building for my own use, with a lot of help from Claude, Anthropic's AI model. It writes much of the code and tests it on my devices. Expect things to change, to fit my setup and to be missing. You're welcome to look around and borrow ideas.

**To play with it, read the [user manual](MANUAL.md).** It starts with a short first session and ends with all shortcuts. This page describes the rules behind the interface and the current state.

## The rules of the interface

**What belongs to whom**
- **The SEQTRAK holds the truth.** Its settings and patterns count, and the lights show what it does, not what was pressed. The box only remembers what the SEQTRAK can't: moments, movements, saved states and removed patterns.
- **Another project on the SEQTRAK discards all sections and moments.** Nothing on the box survives its restart.
- **Nothing happens by itself.** Saving, restoring and importing scenes are up to you.

**How the controls behave**
- **A column is a track.** Pads, track buttons, the row under them and the mixer strips agree on it. The page buttons (left, right) choose between the drums and the rest.
- **Tap to change, hold to borrow.** What you hold ends when you let go, and the value from before comes back.
- **Strips move a value from where it is.** It never jumps to your finger.
- **Shift means finer or more.** Fixed is about how changes happen, Duplicate stores or copies, Clear removes, Undo brings back: patterns and moments that are cleared or replaced aren't lost at once.
- **What can also be held acts when it is released:** Launch buttons, the pads in Overview, and Undo there.

**What the lights say**
- **Colour says what, movement says how.** Every track has its colour. Pulsing plays, blinking waits.
- **Red is only for recording and deleting.**
- **The display names what you touch,** and then returns to the title.

**What music needs**
- **Changes land in time.** A launch waits for its point in the bar, and loops go on meanwhile.
- **Live changes survive the steps of a loop,** which only change what differs between two moments. A launch by hand restores the whole moment.
- **Whoever touches a control wins,** also over a glide or a movement.
- **Nothing may block.** Notes, clock and controls go on while the box reads or saves. The engine's controls will have to manage the transition while the SEQTRAK loads another project.

## Current state

| Part | State |
|---|---|
| Patterns, mixer, effects and sounds on the APC64 | works |
| Drum pads with effects, note repeat, keys | works |
| Sections, moments, loops, repeats, sequences and glides | works |
| Scenes of the SEQTRAK as moments | works, when you save |
| Saving and restoring the sound of a project | works, until the box restarts |
| Movements, punch-ins, master and VJ channel | works |
| Level meter | works while the visualizer runs |
| ENGINE channel | reserved, does nothing yet |
| TouchOSC | the OSC side works, there are no pages yet |

## Next

- **A recorder** that writes the MIDI of a jam into a `.dawproject` file, to render it later on a computer. It will also be the way to keep sections and moments.
- **A sound engine in SuperCollider** that covers the transition while the SEQTRAK switches projects.
- **Visuals played from the APC64's Custom mode,** beside the ones that follow the music.
- **TouchOSC pages** for editing sounds in depth.

## How it fits together

| Folder | Contents |
|---|---|
| [`seqtrak/`](seqtrak/README.md) | Every documented SEQTRAK parameter over OSC, and its current state |
| [`apc64/`](apc64/README.md) | Every APC64 control, light and display line over OSC, in DAW mode |
| [`mother/`](mother/README.md) | What the controls mean: the whole interface |
| [`visualizer/`](visualizer/README.md) | What a visualizer needs to follow the music |

- **Device folders make no musical decisions.** They translate between a device and readable names. What a pad or a button means is decided in `mother/`.
- **`main.scd`** connects everything. The box runs it at every start and after every push.
- **Every folder has simulated tests** that run without the devices.

## License

GPL-3.0, see [LICENSE](LICENSE). The SEQTRAK's parameter names and value lists come from Yamaha's documentation and are not covered by it. This project is not connected to Yamaha, AKAI, Hexler (TouchOSC) or Anthropic.
