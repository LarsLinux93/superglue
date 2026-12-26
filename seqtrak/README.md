# SEQTRAK over OSC

13,000 parameters with readable addresses, so a TouchOSC page needs no SysEx. [ADDRESSES.md](ADDRESSES.md) lists them all.

    x = Seqtrak.new;
    SeqtrakMIDI(x, MIDIOut(0));    // after MIDIClient.init, the SEQTRAK can be plugged in later
    SeqtrakOSC(x);

    x.set("/seqtrak/track/5/volume", 90);
    x.get("/seqtrak/track/5/volume");

Without the device, use `SeqtrakSimulator(x)` instead of `SeqtrakMIDI`.

## Messages

Numbers count from 1, as on the device. Tracks are 1-11: 8 and 9 are the synths, 10 is DX, 11 the sampler.

| Send | Effect |
|---|---|
| `/seqtrak/track/5/volume 90` | Sets the SEQTRAK's own number |
| `/seqtrak/track/5/volume/norm 0.7` | The same, from 0 to 1, for faders and knobs |
| `/seqtrak/track/5/volume` | Asks for the value once |
| `/seqtrak/watch PATH PATH ...` | Shows these parameters from now on, instead of the earlier ones. A path can be a folder, and `*` stands for every number: `/seqtrak/track/*/volume`. Up to 2,000 parameters |
| `/seqtrak/reply_port 9000` | Sends answers to this port instead of the one the message came from |

For each watched parameter you receive its value, `/norm`, `/text` ("115 BPM", "SPX HALL") and, for effect parameters, `/name` ("Reverb Time").

- **Send `/seqtrak/watch` when a page opens.** Known values arrive at once, then all are read from the device. A page of 130-250 values takes 0.6-1.6 s.
- **The control you move only gets `/text` back**, so it doesn't jump. Everyone else gets everything.
- **The device has the last word.** Each change is read back 0.3 s later, and if the SEQTRAK chose another value, that one is sent out.
- **Effects:** setting `type` loads the new effect's values, names and ranges. An unused parameter has an empty name.
- **Another project:** the SEQTRAK answers nothing for a while. Then patterns, mutes and volumes are read first, everything else that is watched next, and the rest is forgotten until someone asks. Reading never blocks notes, clock or controls.
- **Limits:** numbers are kept in their documented range. `/seqtrak/system` can only be read, except `record_quantize_value`.
- **Transport:** `/seqtrak/live/playing` and `/seqtrak/live/recording`, 1 or 0. It only records while it plays. `/seqtrak/project/tempo` is in BPM.

## Data

`tools/generate.py` builds `data/` and `ADDRESSES.md` from [seqtrak-editor](https://github.com/LarsLinux93/seqtrak-editor), which only contains what Yamaha documents. `data/live.tsv` is written by hand and holds undocumented addresses. The names and value lists come from Yamaha's SEQTRAK Data List and are not covered by this repository's license.

## Tests

    seqtrak/tests/run                 # simulated SEQTRAK
    seqtrak/tests/run device.scd      # real one; start its audio first. Changes three settings and puts them back
