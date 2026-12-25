// Prints every strip page of every track with the values of the real SEQTRAK. Changes nothing, and needs no APC64.
(
var x = Seqtrak.new, apc = APC64.new, asim = APC64Simulator(apc), u;
var settle = { 0.05.wait; while { x.pending > 0 } { 0.02.wait }; 0.05.wait };
{ try {
	MIDIClient.init(1, 1, verbose: false);
	MIDIClient.sources.do { |s| if(s.device == "SEQTRAK") { MIDIIn.connect(0, s) } };
	MIDIClient.destinations.do { |d| if(d.device == "SEQTRAK") { MIDIOut(0).connect(d) } };
	SeqtrakMIDI(x, MIDIOut(0)); SeqtrakOSC(x);
	apc.check; 0.3.wait;
	u = Surface(x, apc, {});
	settle.value;
	11.do { |i|
		if(i == 7) { u.selectPage(1) }; u.selectTrack(i + 1); settle.value;
		if(#[0, 7].includes(i)) { #[pan, sends, volume].do { |m| u.selectMode(m); settle.value;
			"% %: %".format(["DRUMS", "OTHER"][u.page], m, u.shown.collect { |s| s !? { x.text(s[1]) } }).postln } };
		"-- % pattern %".format(u.name, x.get("/seqtrak/track/%/pattern_select".format(i + 1)) + 1).postln;
		#[channel, device].do { |m|
			u.selectMode(m); settle.value;
			u.pages.size.do {
				var line = 8.collect { |k| apc.noteOn(0, 82 + k, 0);
					if(u.shown[k].isNil) { "-" } { apc.set("display/1", ["?"]); u.touch(k, true); u.touch(k, false); asim.text[0] ++ "=" ++ asim.text[1] } };
				"  %: %".format(u.pages[u.modePage][0], line.join(" | ")).postln;
				u.selectMode(m); settle.value
			}
		}
	}
} { |e| e.reportError }; 0.exit }.fork(AppClock);
)
