// Sends the visualizer what it needs to follow the music: the SEQTRAK's notes and its master effect controls.
// Everything else stays out: clock, SysEx, other controls and the APC64.
// It uses Linux's built-in "Midi Through" port, which every program can read and nothing else here uses.
VisualizerMIDI {
	classvar <controls = #[102, 103, 104, 105, 106];    // master effect 1 (three), 2 and 3
	var <seqtrakMIDI, <out, functions;

	*new { |seqtrakMIDI| ^super.newCopyArgs(seqtrakMIDI).init }

	init {
		var port = MIDIClient.destinations.detect { |d| d.device.containsi("midi through") };
		if(port.isNil) { "VisualizerMIDI: there is no Midi Through port".warn; ^this };
		out = MIDIOut(0, port.uid);
		out.latency = 0;    // otherwise everything comes 0.2 s late
		functions = (
			noteOn: { |source, channel, note, velocity|
				if(seqtrakMIDI.isSeqtrak(source)) { out.noteOn(channel, note, velocity) } },
			noteOff: { |source, channel, note, velocity|
				if(seqtrakMIDI.isSeqtrak(source)) { out.noteOff(channel, note, velocity) } },
			control: { |source, channel, number, value|
				if(controls.includes(number) and: { seqtrakMIDI.isSeqtrak(source) }) { out.control(channel, number, value) } }
		);
		functions.keysValuesDo { |type, f| MIDIIn.addFuncTo(type, f) }
	}

	free { functions !? { functions.keysValuesDo { |type, f| MIDIIn.removeFuncFrom(type, f) } }; functions = nil }
}
