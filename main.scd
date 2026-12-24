// JamBox runs this after every push, once the sound server is ready.
// It has already opened MIDI: input 0 hears every device, and each layer sends to its own device through output 0.
(
~seqtrak = Seqtrak.new;
SeqtrakMIDI(~seqtrak, MIDIOut(0));
SeqtrakOSC(~seqtrak);

~apc64 = APC64.new;
APC64MIDI(~apc64);
APC64OSC(~apc64);

"superglue: % SEQTRAK addresses".format(~seqtrak.table.params.size).postln;
)
