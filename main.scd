// JamBox runs this after every push, once the sound server is ready.
// It has already opened MIDI: output 0 is the SEQTRAK, input 0 hears every device.
(
~seqtrak = Seqtrak.new;
SeqtrakMIDI(~seqtrak, MIDIOut(0));
SeqtrakOSC(~seqtrak);
"superglue: % SEQTRAK addresses".format(~seqtrak.table.params.size).postln;
)
