# superglue

superglue turns a small groovebox and a pad controller into one instrument for building and performing music, without a computer on stage. It is written in SuperCollider, a programming language for sound and music.

These are tools I'm building for my own use, with a lot of help from Claude, Anthropic's AI model. It writes much of the code and tests it on my devices. Expect things to change, to fit my setup and to be missing. You're welcome to look around and borrow ideas.

**To play with it, read the [user manual](MANUAL.md).** This page explains the idea, the rules behind the interface and the current state.

## The idea

| Device | Its part |
|---|---|
| **Yamaha SEQTRAK** | A groovebox: it holds the music and makes all the sound. It has 11 tracks: seven for drums, three for synths, one for samples |
| **AKAI APC64** | A controller with 64 pads, eight touch strips and many buttons. It makes no sound, it is what you play on |
| **The box** | A small TV box with Linux. It runs superglue, which connects the two |

The SEQTRAK is small, so many of its functions are hidden behind button combinations. superglue spreads them out over the APC64, and adds functions of its own, such as building the arrangement of a song while it plays.

**How a song is built, from small to large:**

| Word | What it is |
|---|---|
| **Pattern** | A few bars of notes for one track, such as a drum beat. Every track has up to six, and one of them plays |
| **Moment** | A snapshot of all tracks: which patterns play, which tracks are silent, how loud everything is. For example "only drums and bass" |
| **Section** | A part of the song, such as the verse or the chorus. It has up to eight moments and its own button |
| **Loop** | Several moments of a section that play one after the other and repeat |
| **Sequence** | Several sections that play one after the other, up to a whole song |

The SEQTRAK has something similar to a moment, called a **scene**: a choice of patterns and silent tracks. superglue can turn a project's scenes into moments, so there is something to start with.

**What you do while it plays:**

| Word | What it is |
|---|---|
| **Launch** | Starting a section. It waits for the next bar, so it always comes in on the beat |
| **Glide** | The volumes move smoothly to the next moment instead of jumping |
| **Movement** | You move a strip, and superglue repeats that in time with the music |
| **Punch-in** | An effect that lasts only as long as you hold its button |

## The rules of the interface

These keep it predictable, and every new function has to follow them.

**Who is in charge**
- **The SEQTRAK is always right.** The lights show what it really does, not which button was pressed last.
- **superglue only remembers what the SEQTRAK can't,** such as moments and movements. It forgets them when another project is loaded or the box restarts.
- **Nothing is saved, restored or imported by itself.** You decide when.

**How the controls behave**
- **A column is a track.** The pads, the buttons around them and the volume strips in one column all belong to the same track.
- **Tap to change, hold to borrow.** Tap Mute, and the track stays silent. Hold it, and the track is back when you let go.
- **Values never jump.** A strip moves a value from where it is, wherever you touch it.
- **Neutral is always one swipe away.** Settings with a middle, such as pan, stop there until you swipe again.
- **Buttons keep their meaning.** Shift is for finer steps or a second function, Duplicate stores or copies, Clear removes, and Undo brings back.
- **Your hand comes first.** If you move a volume while it glides, the glide lets go of it.

**What the lights say**
- **Colour says what, movement says how.** Every track has its own colour. A pulsing light is playing, a blinking one is waiting for its turn.
- **Red is only for recording and deleting.**
- **The display names what you touch,** and shows its value.

**What music needs**
- **Changes come in on the beat.**
- **Your own changes survive a loop.** When it goes from one moment to the next, only what differs between the two changes. Launching a section by hand sets everything as it was stored.
- **Nothing may interrupt the music or the controls,** not even loading another project.

## Current state

| Function | State |
|---|---|
| Choosing and editing patterns, volumes, effects and sounds | works |
| Playing drums and synths on the pads | works |
| Macros for our own synth sounds, and Boost, which pushes what suits a sound | built, not judged by ear yet |
| Moments, sections, loops, sequences and glides | works |
| Turning the SEQTRAK's scenes into moments | works |
| Saving the sound of a project and bringing it back | works, until the box restarts |
| Movements and punch-ins | works |
| Following and controlling live visuals, which are a separate program, with six looks on the pads | works |
| Showing the volume of the whole mix on the pads | works while the visuals run |
| A sound engine of its own, see below | not built yet, it will share the AUX/USB channel |
| Pages for TouchOSC, a touchscreen app | not built yet, but superglue already understands its messages |

## Next

- **A recorder** that writes down everything that was played, as a file for music software (`.dawproject`), to finish it later on a computer. It will also be the way to keep sections and moments.
- **A sound engine on the box.** The SEQTRAK goes silent for a moment when it loads another project. The engine will fill that gap, so one song can lead into the next.
- **TouchOSC pages** for editing sounds in depth.

## How it fits together

| Folder | Contents |
|---|---|
| [`seqtrak/`](seqtrak/README.md) | Talks to the SEQTRAK: gives each of its 13,000 settings a readable name |
| [`apc64/`](apc64/README.md) | Talks to the APC64: its buttons, pads, strips, lights and display |
| [`mother/`](mother/README.md) | Decides what the controls mean. This is the interface described above |
| [`visualizer/`](visualizer/README.md) | Tells the visuals what the music does |

- **The two device folders make no musical decisions.** They can be used on their own, also from other programs over OSC, a network protocol for music software.
- **`main.scd`** connects everything. The box runs it at every start and after every update.
- **Every folder has tests** that run without the devices.

## License

GPL-3.0, see [LICENSE](LICENSE). The SEQTRAK's parameter names and value lists come from Yamaha's documentation and are not covered by it. This project is not connected to Yamaha, AKAI, Hexler (TouchOSC) or Anthropic.
