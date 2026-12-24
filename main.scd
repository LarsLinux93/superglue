// This runs once the sound server is ready. Every push to main starts it again.
// The code below only tests the connections. Replace it with your own.
(
// OSC: /ping answers /pong.
OSCdef(\ping, { |msg, time, sender| sender.sendMsg("/pong") }, "/ping");

// OSC: /test plays one quiet tone into the SEQTRAK's USB track.
OSCdef(\test, {
    { SinOsc.ar(440, 0, 0.05) * EnvGen.kr(Env.linen(0.05, 0.9, 0.05), doneAction: 2) ! 2 }.play;
}, "/test");

// MIDI: report the first note after each start.
MIDIdef.noteOn(\firstNote, { |velocity, note, channel|
    "First MIDI note: % on channel %".format(note, channel + 1).postln;
}).oneShot;
)
