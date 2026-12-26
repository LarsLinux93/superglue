# APC64 over OSC

Every control, light and display line of an AKAI APC64 in DAW mode. Nothing here has a meaning yet: a pressed pad only lights up if someone sets its light.

    ~apc64 = APC64.new;
    APC64MIDI(~apc64);    // after MIDIClient.init. Finds the APC64 whenever it is plugged in
    APC64OSC(~apc64);

    ~apc64.set("pad/1/light", [\green, \pulse4]);

Without the device, use `APC64Simulator(~apc64)` and `~apc64.check` instead of `APC64MIDI`.

## Controls

You receive these. If you send one, it counts as a touch, so a TouchOSC page can press pads too.

| Address | Values |
|---|---|
| `/apc64/pad/1` to `64` | 127 pressed, 0 released. 1 is at the bottom left, 8 at the bottom right |
| `/apc64/track/1` to `8` | Track buttons |
| `/apc64/track_control/1` to `8` | Track control row |
| `/apc64/scene/1` to `8` | Scene buttons |
| `/apc64/button/NAME` | `play` `rec` `stop`, `up` `down` `left` `right`, `tempo` `clear` `duplicate` `quantize` `fixed` `undo`, `rec_arm` `mute` `solo` `clip_stop`, `shift`, and for the strips `device` `volume` `pan` `sends` `channel` `strips_off` |
| `/apc64/strip/1` to `8` | 0 to 1 |
| `/apc64/strip/1/touch` | 127 touched, 0 let go |
| `/apc64/encoder` | 1 for each step right, -1 left. `/apc64/encoder/press` for the button |
| `/apc64/view` | `session` `overview` `note` `chord` `drum` `step` `project` `custom` |
| `/apc64/notes`, `/apc64/custom` | Note, velocity and channel, played in the APC64's own views. Also `/pressure`, and `/apc64/custom/control` |
| `/apc64/connected` | 1 while the APC64 is there. Read-only |

## Lights and display

| Address | Values |
|---|---|
| `/apc64/pad/1/light` | Colour, then optionally how. The same for `track`, `track_control`, `scene`, `button` and `encoder/press`. Scenes, buttons and the encoder have one colour: 0 is off, anything else on |
| `/apc64/strip/1/light` | Colour, then `bar`, `redbar`, `bipolar`, `redbipolar` or `off` |
| `/apc64/strip/1/show` | The position of the strip's light, 0 to 1 |
| `/apc64/display/1` and `2` | A line of up to 14 characters |
| `/apc64/display/show` | 1: this text, 0: the APC64's own menus |
| `/apc64/display/light` | Colour. The APC64 also uses it for the root notes in its Note view |
| `/apc64/view` | Switches to `session`, `note`, `chord`, `step` or `custom` |
| `/apc64/drums` | 1: the Note button shows drum pads, 0: keys |

- **Colours:** `off` `dimwhite` `grey` `white` `red` `orange` `yellow` `lime` `green` `mint` `teal` `cyan` `blue` `purple` `magenta` `pink`, or a number from 0 to 127 of Ableton's palette.
- **How:** `dim10` `dim25` `dim50` `dim60` `dim75` `dim90` `full` (normal), `pulse16` `pulse8` `pulse4` `pulse2`, `blink24` `blink16` `blink8` `blink4` `blink2`, or a number from 0 to 15 in this order.

`/apc64/watch PATH PATH ...`, `/apc64/reply_port` and asking for a single address work [as for the SEQTRAK](../seqtrak/README.md#messages), but without `*`. `/apc64/watch /apc64` shows everything. What you send isn't sent back to you.

## Good to know

- **The layer remembers the lights.** They come back after a view change or when the APC64 is plugged in again.
- **Session view has no velocity:** its pads always send 127. The drum view sends the same `/apc64/pad` addresses with real velocity. For expressive playing, use the APC64's Note view, whose pads and lights it manages itself. The buttons and strips around them still work.
- **In its own views** (all but `session` and `overview`) the APC64 needs the display for its settings. While `/apc64/display/show` is 1, its menus stay hidden.
- **In Custom view** most buttons are silent.
- **The view buttons and the project menu** stay with the APC64. Only the new view is reported.
- **Shift** is an ordinary button here, and most others arrive as usual while it is held. What they do together is up to the mother patch.
- **Shift + scene 5 never arrives.** It is labelled Save, and the APC64 saves its own project then and says so on the display. Scene 6 (Save to) probably does the same.
- **`session` and `overview`** share one button, which switches between the two.

The messages come from the [apc64-control](https://github.com/esazhin/apc64-control) project's protocol description, partly read from Bitwig's extension.

## Tests

    apc64/tests/run                 # simulated APC64
    apc64/tests/run device.scd      # real one: shows a test picture and prints what you touch for 30 seconds
