# superglue

SuperCollider code that turns a Yamaha SEQTRAK, an AKAI APC64 and TouchOSC into one instrument for building and performing music. It runs on a small Armbian TV box, without a computer on stage.

These are tools I'm building for my own use, with a lot of help from Claude, Anthropic's AI model. It writes much of the code and tests it on my devices. Expect things to change, to fit my setup and to be missing. You're welcome to look around and borrow ideas.

## What works now

The APC64 plays the SEQTRAK, on two pages: the seven drum tracks, and the synths, DX and sampler with four more channels beside them. A column is a track, and the lights show what the SEQTRAK is doing.

| Control | What it does |
|---|---|
| Pads in Session view | Choose one of a track's six patterns |
| Pads in drum view | Play a drum, each pad with a different amount of short decay, reverb, delay or filter. The pads beside them repeat a held drum in time |
| Touch strips | Volume, pan, sends, EQ, insert effect and sound settings, with real names and values on the display |
| Control Row | Mute, solo, arm for recording movements, or punch-in effects. Tap to switch, hold to do it only for that time |
| Launch buttons | Eight sections of a song with eight moments each |
| Clear, Undo, Duplicate | Clear, bring back, copy and double patterns while everything plays |
| Quantize, Tempo + encoder | The SEQTRAK's recording quantize and tempo |
| Shift + Launch 8 | Panic: stops playback and all sounds |

**A moment is a photo of the arrangement:** pattern, mute, volume, pan, reverb and delay of all tracks, and the recorded movements. The music itself stays on the SEQTRAK.

- **Duplicate + Launch** stores what you hear as the section's next moment. Later changes don't alter it.
- **Launch** plays the section at the next bar, or at another point set with Shift + track button. **Fixed + Launch** waits until the section that plays has finished its loop. The display counts down to it.
- **Holding Launch** shows the section's moments in the right-most column. **Overview** shows all of them, to choose, replace, clear and undo.
- **Shift + Quantize** saves the whole sound of the project: mixer, patterns, mutes, sound settings, effects and tempo. **Undo + Launch 5** brings it back, whatever happened since. Pressed again, it brings back the state saved before that.
- **Saving also imports the SEQTRAK's scenes** if there are no moments yet: scenes 1 and 2 become section 1 and its loop, scenes 3 and 4 section 2, and so on, with the levels of that time.
- **Another project** on the SEQTRAK discards all sections and moments. Saved states are kept for each project until the box restarts superglue.
- **Loops:** each section can have one. In Overview, hold one of its moments and press another: launching the section now plays all moments between them in order, each for its length. Tap a single moment to play only that one.
- **Repeats:** hold Launch and turn the encoder, 1 to 64 times. They count in a sequence only, a section launched alone plays until you launch something else.
- **Sequence:** hold one Launch button and press another. All sections between them play in order, each with its loop and repeats, and then again from the first. Launching a single section ends it.
- **Length:** in Overview, hold a moment and turn the encoder: automatic, or 1 to 128 bars. With Shift it moves by single bars. Automatic is as long as the longest pattern that can be heard.
- **Fixed** switches glides on or off: levels then move before a change and arrive together with it, and tracks that end fade out. Fixed + track button sets how long. If the launch comes sooner than that, the glide is shorter.

**Movements** are recorded from the strips of an armed track, and repeat every 1, 2, 4 or 8 bars. They belong to the setting and not to the strip, and each moment has its own.

**The channels beside the synths** have no patterns, only strips. Those of the master and VJ channel can be recorded as movements too.

| Channel | Strips on Device |
|---|---|
| AUX/USB | Volume, pan and sends of the SEQTRAK's USB and line inputs |
| Engine | Nothing yet, see below |
| Master | The five master effect knobs, then reverb, delay and insert effect of all tracks but the sampler. Only while they are touched: everything returns when you let go |
| VJ | Eight controls for the visuals |

**Page punch-ins** change the tracks of the page, but not the sampler. They are buttons 1 to 4 of the punch-in row.

| Button | Drum page | Synth page |
|---|---|---|
| 1 | High-pass, grows | High-pass, grows |
| 2 | Short: sounds get shorter | Low-pass, grows |
| 3 | Slide up: an octave up to the next launch | Octave up |
| 4 | Pumping: the kick ducks the whole mix | Octave down |

Those that grow do so up to the next launch, or for one bar. Pumping needs a compressor with a side chain as the last master effect.

**The level of the whole mix** is on column 7 of the synth page, as long as the visualizer runs. The height is the level, 6 dB per pad. The colours show what it is made of: orange for bass, green for mids, cyan for highs. The top pad blinks white when it clips.

**Mute and Solo on the master** (button 7 on the synth page): Mute switches off the first three master effects, Shift + Mute sets them to neutral (dry, or Beat Repeat and Vinyl Break switched off) and ends their movements, Solo leaves only the kick and the bass. The bass is every synth with a sound from the category Bass, otherwise SYNTH1.

**Master punch-ins** play the values of the master strips in time with the beat, whatever effects are loaded. They are buttons 5 to 8 of the punch-in row, four on each page. While one is held, the track buttons set its rate, from 8 bars to 1/32, and it remembers that until the box restarts.

| Button | Drum page | Synth page |
|---|---|---|
| 5 | Cascade: a wave through all values, step by step | Swirl: the knobs circle one after the other |
| 6 | Dice: random steps that repeat, new ones every time | Throws: single steps go into reverb or delay |
| 7 | Polyrhythm: each knob has its own number of steps | Seesaw: two groups of knobs tip in triplets |
| 8 | Build: faster and deeper towards the next launch | Saws: ramps at five speeds at once |

**Cleared or replaced patterns** stay on the box until it restarts, two for each track. The two lowest pad rows show them, and Undo brings them back.

## Next

- **A sound engine in SuperCollider** that covers the transition while the SEQTRAK switches projects.
- **Visuals played from the APC64's Custom mode,** beside the ones that follow the music.
- **TouchOSC pages** for editing sounds in depth. The OSC side for it works already.

## How it fits together

| Folder | Contents | Status |
|---|---|---|
| [`seqtrak/`](seqtrak/README.md) | Every documented SEQTRAK parameter over OSC, and its current state | works |
| [`apc64/`](apc64/README.md) | Every APC64 control, light and display line over OSC, in DAW mode | works |
| `mother/` | What the controls mean: everything described above | works, growing |
| `visualizer/` | What a visualizer needs to follow the music, on the MIDI port "Midi Through" | works |
| `touchosc/` | TouchOSC pages | planned |

- **Device folders make no musical decisions.** They translate between a device and readable names. What a pad or a button means is decided in `mother/`.
- **The SEQTRAK has the last word** on its own settings and patterns. The box only remembers moments and what was removed.
- **The visualizer gets** the SEQTRAK's notes with velocity (channels 1 to 11), and its master effect CCs (102 to 106). Everything that is only for the visuals is on channel 15: the VJ strips as CC 20 to 27, and a note for as long as a punch-in effect is active: 0 to 7 for the buttons on the drum page, 8 to 15 on the other one. It answers there with the level of the sound: CC 30, and CC 31 to 33 for bass, mids and highs. Nothing from the APC64 is passed on: its Custom mode reaches the visualizer through its own port, "APC64 Custom".
- **Every folder has simulated tests** that run without the devices, for example `mother/tests/run`.

## License

GPL-3.0, see [LICENSE](LICENSE). The SEQTRAK's parameter names and value lists come from Yamaha's documentation and are not covered by it. This project is not connected to Yamaha, AKAI, Hexler (TouchOSC) or Anthropic.
