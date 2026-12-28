// Pretend input from the SEQTRAK (source 1) and another device (source 2), and what the visualizer gets of it.
( var passed = 0, failed = 0, sent = List.new, v;
var check = { |what, value, expected|
	if(value == expected) { passed = passed + 1 } { failed = failed + 1; "FAILED %: got %, expected %".format(what, value, expected).postln }
};
{ try {
	v = VisualizerMIDI((isSeqtrak: { |self, source| source == 1 }, isEcho: { |self, channel, number| channel == 9 }), (
		noteOn: { |self, channel, note, velocity| sent.add([\on, channel, note, velocity]) },
		noteOff: { |self, channel, note, velocity| sent.add([\off, channel, note, velocity]) },
		control: { |self, channel, number, value| sent.add([\control, channel, number, value]) }), 3);
	check.("begins with all punch-ins off", sent.asArray, 16.collect { |n| [\off, 14, n, 0] }); sent.clear;
	[1, 2].do { |source|
		MIDIIn.doNoteOnAction(source, 9, 60, 87); MIDIIn.doNoteOffAction(source, 9, 60, 0);
		MIDIIn.doControlAction(1, 9, 105, 50);    // the echo of a punch-in
		[7, 74, 101, 102, 103, 104, 105, 106, 107, 120, 123].do { |n| MIDIIn.doControlAction(source, 0, n, 50) };
		MIDIIn.doBendAction(source, 0, 9000); MIDIIn.doTouchAction(source, 0, 50); MIDIIn.doProgramAction(source, 0, 3);
		if(source == 1) {
			check.("notes and master effects", sent.asArray, [[\on, 9, 60, 87], [\off, 9, 60, 0]] ++ (102..106).collect { |n| [\control, 0, n, 50] }); sent.clear
		} { check.("nothing from other devices", sent.size, 0) }
	};
	MIDIIn.doNoteOnAction(1, 14, 3, 100); check.("the punch-ins' channel is theirs", sent.size, 0);
	v.punch(8, true); v.punch(8, false); check.("punch-in", sent.asArray, [[\on, 14, 8, 127], [\off, 14, 8, 0]]); sent.clear;
	v.knob(105, 40); v.knob(107, 40); v.vj(0, 5); v.vj(7, 127);
	{ var before = sent.asArray; sent.clear; v.pad(0); v.pad(31); check.("pads", sent.asArray, [[\on, 14, 16, 127], [\off, 14, 16, 0], [\on, 14, 47, 127], [\off, 14, 47, 0]]); sent.clear; sent.addAll(before) }.value;
	check.("knobs and VJ controls", sent.asArray, [[\control, 0, 105, 40], [\control, 14, 20, 5], [\control, 14, 27, 127]]); sent.clear;
	// The level comes from its own port (source 3) only, and nothing from there is passed on.
	{
		var heard = List.new; v.onLevel = { |value| heard.add([\level, value]) }; v.onBand = { |i, value| heard.add([i, value]) };
		[31, 32, 33, 30, 20, 27, 34, 102].do { |n| MIDIIn.doControlAction(3, 14, n, 70) };
		MIDIIn.doControlAction(3, 13, 30, 70); MIDIIn.doControlAction(2, 14, 30, 70); MIDIIn.doControlAction(1, 14, 30, 70); MIDIIn.doNoteOnAction(3, 14, 2, 127); MIDIIn.doNoteOnAction(3, 0, 60, 127);
		check.("level and bands", [heard.asArray, sent.size], [[[0, 70], [1, 70], [2, 70], [\level, 70]], 0])
	}.value;
	v.free; MIDIIn.doNoteOnAction(1, 9, 60, 87); check.("freed", sent.size, 0)
} { |e| failed = failed + 1; e.reportError };
"% passed, % failed".format(passed, failed).postln; failed.min(1).exit }.fork(AppClock) )
