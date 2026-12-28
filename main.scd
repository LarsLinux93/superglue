// JamBox runs this after every push, once the sound server is ready.
// It has already opened MIDI: input 0 hears every device, and each layer sends to its own device through output 0.
(
~seqtrak = Seqtrak.new;
~seqtrakMIDI = SeqtrakMIDI(~seqtrak, MIDIOut(0));
SeqtrakOSC(~seqtrak);

~apc64 = APC64.new;
APC64MIDI(~apc64);
APC64OSC(~apc64);

~surface = Surface(~seqtrak, ~apc64, { |channel, note, velocity| ~seqtrakMIDI.note(channel, note, velocity) });

~surface.silence = { ~seqtrakMIDI.silence };

~visualizer = VisualizerMIDI(~seqtrakMIDI);    // notes, master effects and held punch-ins, on the port "Midi Through"
~surface.master.onControl = { |channel, number, value| ~seqtrakMIDI.control(channel, number, value) };
~surface.pagePunches.onBend = { |channel, value| ~seqtrakMIDI.bend(channel, value) };
~surface.master.onKnob = { |number, value| ~visualizer.knob(number, value) };
~visualizer.onLevel = { |value| ~surface.meter.level = value };
~visualizer.onBand = { |i, value| ~surface.meter.band(i, value) };
~surface.master.onVJ = { |i, value| ~visualizer.vj(i, value) };
~surface.looks.onPad = { |number| ~visualizer.pad(number) };
~surface.looks.onStrip = { |i, value| ~visualizer.vj(i, value) };
~surface.onPunch = { |number, on| ~visualizer.punch(number, on) };

// The box asks for this before it stops SuperCollider, as a plain stop runs nothing any more. Only from the box itself.
OSCdef(\superglueStop, { |message, time, from| if(from.ip == "127.0.0.1") { ~surface.stop { { 0.exit }.defer } } }, "/superglue/stop");

"superglue: % SEQTRAK addresses".format(~seqtrak.table.params.size).postln;
)
