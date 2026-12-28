# User manual

You play the SEQTRAK, a groovebox, with the pads, strips and buttons of the APC64. The small box between them needs no attention. What the special words mean is under [Words](#words).

[Start here](#start-here) · [Playing](#playing) · [Building a song](#building-a-song) · [Shortcuts](#shortcuts) · [Words](#words) · [If something is odd](#if-something-is-odd)

## Start here

1. **Connect** the SEQTRAK and the APC64 to the box by USB and switch everything on. When the display shows `DRUMS / volume`, it's ready.
2. **Load a project** on the SEQTRAK. The display shows `loading` for a moment.
3. **Press Shift + Quantize.** This saves the sound, so you can always return to it, and turns the SEQTRAK's scenes into sections.
4. **Press Play.** Each column of pads is a track, and the bright pad is the pattern that plays. Tap another one.
5. **Touch a strip.** It changes the volume of its column.
6. **Tap Launch 1, then Launch 2.** The display counts down, and the new section comes in on the beat.
7. **Lost in your own changes?** Hold Undo and press Launch 5. The sound from step 3 is back.

**Three things explain almost everything:**
- **A column is a track.** Left and right switch between the drums and the other tracks.
- **Tap to change, hold to borrow.** What you hold ends when you let go.
- **The SEQTRAK holds the truth.** To keep your changes, save the project on the SEQTRAK. The box forgets everything when it restarts.

| Column | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
|---|---|---|---|---|---|---|---|---|
| **Drum page** | KICK | SNARE | CLAP | HAT1 | HAT2 | PERC1 | PERC2 | |
| **Synth page** | SYNTH1 | SYNTH2 | DX | SAMPLER | AUX/USB | MASTER | VJ | – |

On the synth page, the pads of MASTER show the level of the mix while the visuals run. Column 8 is free on both pages: while you hold a Launch button, it shows the moments of that section.

## Playing

### Looks for the visuals

The upper six pads of the VJ column switch the visuals to a look. Each press turns on its own pads of Custom mode, turns off all others, and picks new values for the VJ strips. So press the same pad again for a variation.

| Pad | Look |
|---|---|
| 1 | **Sparse**: only kick and percussion |
| 2 | **Main**: all tracks, mirrored |
| 3 | **Variation**: other colours, sweeping and swaying |
| 4 | **Odd length**: echoes and copies in steps of 3, 5, 7 or 11 |
| 5 | **Dense**: the wall fills up |
| 6 | **Fill**: hard cuts, zooming with the kick |

**VJ in the Mute row** turns all pads off, also those from Custom mode. The strips stay where they are.

**VJ in the Solo row** lets only the kick strike the wall. The look stays, and you can change it meanwhile. Tap again to bring the other tracks back, or hold the button for as long as you want it.

### Patterns

The upper six rows of pads are the six patterns of each track, pattern 1 at the top. The two lowest rows show what you cleared or replaced, and Undo brings it back.

**A new SEQTRAK project has only three patterns per track.** Switch it to six on the SEQTRAK first: hold a Track knob and press Drum keys 4 to 6, lit in blue. When they turn white, all six are there. Save the project to keep it that way.

### Strips

Six buttons choose what the strips do. Press the same button again for its next page.

| Button | Strips |
|---|---|
| Volume, Pan | One strip for each column. Strip 8: all drums or all synths |
| Sends | Reverb, then delay. Strip 8: all drums or all synths |
| Channel Strip | Of the selected track: filter, resonance, reverb, delay, then the three main controls of its insert effect, and Boost on the drums and on tagged synth sounds |
| Device | Sound of the selected track, then more sound. On SYNTH1 and SYNTH2, tagged sounds have eight macros instead |
| Off | Nothing |

Select a track with the track buttons. MASTER, VJ and AUX/USB have their own strips on Channel Strip and Device. The master's only work while you touch them.

**A strip moves a value from where it is,** wherever you touch it: up is more, down is less. The lower two thirds are for fine changes, the top third for big ones. **Turn the encoder** to change how fine: a lower number is finer at the bottom and faster at the top, 100% is the same everywhere. It starts at 70% after a restart.

**Strip 8 of Volume, Pan and Sends** moves all tracks of the page together, but not AUX/USB. It only works while you touch it: let go, and every track is back where it was. Volume keeps the balance between the tracks. Sends go up on all tracks, also on dry ones. Pan pushes everything to one side. Rec Arm doesn't record it.

**Settings with a middle stop there,** such as pan and the filter on Channel Strip. One swipe along the whole strip takes them back to neutral. To go past it, lift your finger and swipe again. While a movement is recorded, they don't stop.

**Boost** pushes the EQ of a drum to what suits it, for example more depth and click for the kick. At the bottom the sound is as in its patch. What the patch cuts stays cut, what it raises is raised further. It gets louder too. Another sound starts at 0 again. **Pull it down before you save the project on the SEQTRAK,** otherwise the boosted EQ is saved.

On the synths, Boost lifts the bands where a sound stands out, lowers the others, and adapts the volume so the loudness stays about the same. Only sounds with macros have it.

**Macros** are eight strips that fit the loaded sound. SYNTH1 and SYNTH2 get them if superglue knows the sound and one of its two tags. All other sounds keep the usual Device pages.

- Tag 1, such as "303" or "Juno", chooses strips 5 to 7. Tag 2, such as "Rust" or "Tide", decides how far all strips go and what strip 8 does.
- One strip moves several settings. Every strip starts where the sound is untouched: at the bottom, or in the middle if it works both ways.
- They add to the sound. What you change on the SEQTRAK stays when you take a strip back.
- Another sound starts at rest again. Its strips appear after about half a second.
- **Take them back before you store the sound or the project on the SEQTRAK,** otherwise the moved sound is stored. Moments and Save in superglue always take the untouched one.

A new sound needs one line in `mother/data/sounds.tsv`: its name, its category (Bass, Lead or Pad) and at least one tag, separated by tabs.

### Drum pads and keys

Press **Note** to play the selected track. Synths and DX get keys. A drum gets 16 pads at the bottom left: the first plays it as it is, the others change it, more with each row.

| Pad column | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| **Effect** | Shorter | Reverb | Delay | Darker |

The pads to their right repeat a held drum: 1/4 at the bottom to 1/32 at the top, in straight, triplet and dotted time. Tap one to keep it on, or hold it. On SAMPLER, the first seven pads play its samples.

### The row under the pads

Four buttons choose what it does. Then tap to switch, or hold to do it only for that time.

| Button | The row |
|---|---|
| Mute | Mutes tracks. On MASTER: switches its effects off. On VJ: turns all pads of the visuals off |
| Solo | Lets one track play alone. On MASTER: only kick and bass. On VJ: only the kick strikes in the visuals |
| Rec Arm | Arms tracks, so that strip movements are recorded |
| Clip Stop | Punch-in effects, only while you hold them |

### Movements

Arm a track, press Play and move a strip. The movement repeats every 1, 2, 4 or 8 bars. Each moment has its own movements, so store it with Duplicate + Launch to keep it: launching another moment ends it.

### Punch-ins

| Button | Drum page | Synth page |
|---|---|---|
| 1 | High-pass | High-pass |
| 2 | Short: shorter sounds | Low-pass |
| 3 | Slide up | Octave up |
| 4 | Pumping: the kick ducks the mix | Octave down |
| 5 | Cascade: a wave through all master effects | Swirl: the effects circle |
| 6 | Dice: random steps, new every time | Throws: single steps into reverb or delay |
| 7 | Polyrhythm: every effect in its own rhythm | Seesaw: two groups tip in triplets |
| 8 | Build: faster and deeper up to the launch | Saws: ramps at five speeds |

1 to 4 change the tracks of the page, except SAMPLER. 5 to 8 play the master effects that are loaded. Pumping needs a compressor with a side chain as the last master effect.

## Building a song

A **moment** is a snapshot of all tracks: which patterns play, which tracks are muted, their volume, pan, reverb and delay, and the movements. A **section** is a part of the song, such as a verse, with up to eight moments. The eight Launch buttons are the sections.

1. **Make it sound right**, then press **Duplicate + Launch**. The section has its next moment.
2. **Tap Launch** to play a section. It comes in at the next bar.
3. **Press Session View** to open Overview. Each row is a section, each pad a moment. Press it again to return.
4. **Make a loop:** in Overview, hold a moment and press another in the same row. The section now plays all moments between them. Tapping a single one ends the loop.
5. **Play sections in sequence:** hold a Launch button and press another. All sections between them play in order, then start over. Launching a single section ends it.

**Length:** a moment is as long as its longest audible pattern. To change that, hold it in Overview and turn the encoder.

**Repeats:** hold a Launch button and turn the encoder. In a sequence, the section plays that often. On its own, a section plays until you launch something else.

**Glides:** tap Fixed, and levels move smoothly instead of jumping. They begin before the change and arrive with it. A long glide needs time, so launch with Fixed + Launch.

**Another project** on the SEQTRAK discards all sections. Press Shift + Quantize to import its scenes: 1 and 2 become section 1, 3 and 4 section 2, and so on. This only happens while there are no moments yet.

## Shortcuts

"+" means: hold the first button, then press or turn the second.

### Everywhere

| Shortcut | What it does |
|---|---|
| **Play**, **Stop** | Starts and stops the SEQTRAK |
| **Rec** | Starts and stops recording on the SEQTRAK |
| **Shift + Launch 8** | Panic: stops playback and all sounds |
| **Shift + Quantize** | Saves the sound, and imports the scenes if there are no moments |
| **Undo + Launch 5** | Brings the saved sound back. Again: the one saved before |
| **Left**, **Right** | Drum page, synth page |
| **Shift + strip** | Finer |
| **Encoder** | How fine the strips are, in Session View and Overview |
| **Tempo + encoder** | Tempo |
| **Tempo**, four taps or more | Tempo by tapping |
| **Quantize + encoder** | How the SEQTRAK quantizes recordings |

### Launching

| Shortcut | What it does |
|---|---|
| **Launch** | Plays the section at the next launch point. Again while it waits: cancels |
| **Fixed + Launch** | Waits until the current loop has ended |
| **Launch + other Launch** | Plays all sections between them in sequence |
| **Launch + encoder** | Repeats in a sequence, 1 to 64 |
| **Launch + up, down** | Chooses the section's moment. Or tap one in the right-most column |
| **Duplicate + Launch** | Stores what you hear as the next moment |
| **Shift + track button** | Launch point: 8 bars to 1/32 |
| **Fixed** | Glides on or off |
| **Fixed + track button** | Length of the glides |
| **Fixed + button in the row** | This track glides, or jumps |

### Overview

| Shortcut | What it does |
|---|---|
| **Session View** | Opens and closes Overview |
| **Pad** | Chooses the moment |
| **Pad + other pad in the row** | Loop between them |
| **Pad + encoder** | Length: automatic, or 1 to 128 bars. With Shift: single bars |
| **Duplicate + pad** | Stores what you hear there |
| **Clear + pad** | Removes the moment |
| **Undo** | Takes back the last store or removal. Again: repeats it |

### Patterns, in Session View

| Shortcut | What it does |
|---|---|
| **Clear + pad** | Clears the pattern |
| **Undo + pad** | Brings back what was cleared or replaced on this track. The lowest row: the one before |
| **Shift + Undo + pad** | Copies the pattern that plays into this pad. If two are kept in the lowest rows: puts the older one there instead |
| **Shift + Duplicate + pad** | Doubles the length, up to 8 bars |

### The row under the pads

| Shortcut | What it does |
|---|---|
| **Shift + MASTER**, in the Mute row | Sets the master effects to neutral for good |
| **Clear + button**, in the Rec Arm row | Removes the track's movements |
| **Punch-in 5 to 8 + track button** | Its speed: 8 bars to 1/32. It remembers that |

## Words

| Word | Meaning |
|---|---|
| **Pattern** | Up to 8 bars of notes of one track. Lives on the SEQTRAK |
| **Scene** | The SEQTRAK's own combination of patterns and mutes |
| **Moment** | A snapshot of all tracks: patterns, mutes, volume, pan, reverb, delay and movements |
| **Section** | Up to eight moments on one Launch button |
| **Loop** | The moments of a section that play in order |
| **Sequence** | Several sections in order, each with its loop and repeats |
| **Launch point** | The place in the bar where a launch lands, normally the next bar |
| **Glide** | Levels move to the next moment instead of jumping |
| **Movement** | A recorded strip gesture that repeats |
| **Punch-in** | An effect for as long as you hold it |
| **Saved sound** | Mixer, patterns, mutes, sound settings, effects and tempo. No notes |

| Light | Meaning |
|---|---|
| **Dim** | There is something |
| **Bright** | Selected or on |
| **Pulsing** | Plays, or an armed track or a solo you might forget |
| **Blinking** | Waits for its turn |
| **Red** | Records |

## If something is odd

| What you see | What to do |
|---|---|
| Launch buttons are dark | There are no moments yet. Press Shift + Quantize, or Duplicate + Launch |
| `nothing saved` | Save first with Shift + Quantize |
| `Save / wait` | The project is still loading. Try again in a moment |
| `SEQTRAK / no answer` | The SEQTRAK is connected but doesn't answer. Check that it's on and not busy with something else |
| `launch waits` | Patterns can't be edited shortly before a launch or the next moment of a loop. Try again after it |
| `stop or mute` | There is no time to edit another pattern while this one plays: too many notes, or faster than about 210 BPM (synths, DX and sampler) or 240 BPM (drums). Stop, or mute the track |
| `check pattern` | The SEQTRAK didn't confirm the edit, for example because another pattern was chosen meanwhile. Listen to the edited pattern and to the one that plays. Undo + pad brings the edited one back |
| `has locks` | The pattern holds knob values for single steps. superglue can't write those back yet, so it leaves the pattern alone |
| `not changed` | The pattern couldn't be read completely, so it was left alone. Stop, or mute the track, and try again |
| `no filter`, `no side chain` | The punch-in has nothing to work with: the tracks have another effect than the LP-HP filter, or the last master effect is no compressor with a side chain |
| A master strip or punch-in does little | It moves whatever effect is loaded on the SEQTRAK. Try another one |
| A track is silent | Look for a pulsing Solo button, then at the Mute row. If only VJ is bright in the Solo row, it isn't about the sound |
| Everything sounds wrong | Undo + Launch 5 |
| A sound hangs | Shift + Launch 8 |

**Don't use Shift + Launch 5,** even though it's labelled Save. It saves the APC64's own project, and superglue never hears about it.
