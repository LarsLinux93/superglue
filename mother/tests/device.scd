// The surface with the real SEQTRAK and APC64, for 180 seconds or as long as SECONDS says. Prints what your touches lead to.
(
var x = Seqtrak.new, apc = APC64.new, midi, u, open = Dictionary.new, count = 0;
var printer = { |object, what, path, values, source|
	if(object === apc) {
		if(path == 'view') { "APC64 view: %".format(values[0]).postln };
		if(path == 'connected') { "APC64 connected: %".format(values[0]).postln };
		if(path == 'drums') { "told the APC64: % (track %)".format(if(values[0] == 1) { "drum pads" } { "keys" }, u !? { u.name } ? "").postln }
	} {
		if(source === u) { "% = %".format(path.path, x.text(path)).postln };
		if(source == \device and: { path.path.asString.endsWith("pattern_select") }) { "SEQTRAK says: % = %".format(path.path, x.text(path)).postln }
	}
};
{ try {
	MIDIClient.init(1, 1, verbose: false);
	MIDIClient.sources.do { |s| if(#["SEQTRAK", "APC64"].any { |n| n == s.device }) { MIDIIn.connect(0, s) } };
	MIDIClient.destinations.do { |d| if(d.device == "SEQTRAK") { MIDIOut(0).connect(d) } };
	midi = SeqtrakMIDI(x, MIDIOut(0)); SeqtrakOSC(x); APC64MIDI(apc);
	x.addDependant(printer); apc.addDependant(printer);
	u = Surface(x, apc, { |channel, note, velocity|
		if(velocity > 0) { midi.out.noteOn(channel, note, velocity); count = count + 1; open[[channel, note]] = true }
			{ midi.out.noteOff(channel, note, 0); open.removeAt([channel, note]) };
		"note % velocity % -> % (channel %)".format(note, velocity, Surface.tracks[channel][0], channel + 1).postln
	});
	("SECONDS".getenv ? "180").asInteger.wait;
	"% notes played, % still held at the end".format(count, open.size).postln;
	open.keysDo { |k| midi.out.noteOff(k[0], k[1], 0) }; 0.1.wait
} { |e| e.reportError }; 0.exit }.fork(AppClock);
)
