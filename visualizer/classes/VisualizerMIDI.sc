// Sends the visualizer what it needs to follow the music: the SEQTRAK's notes and its master effect controls,
// and which punch-in effects are held. Not what these change, nor clock, SysEx, other controls or anything the APC64 plays.
// The APC64's Custom mode is for the visualizer alone, which reads it from the port "APC64 Custom" itself.
// It uses Linux's built-in "Midi Through" port, which every program can read and nothing else here uses.
VisualizerMIDI {
	classvar <controls = #[102, 103, 104, 105, 106];    // master effect 1 (three), 2 and 3
	classvar <punchChannel = 13, <vjChannel = 14;    // from 0, so 14 and 15 on the outside. The SEQTRAK's tracks are on 0 to 10
	var <seqtrakMIDI, <out, functions;

	// out: something else than the port, for tests
	*new { |seqtrakMIDI, out| ^super.newCopyArgs(seqtrakMIDI, out).init }

	init {
		if(out.isNil) {
			var port = MIDIClient.destinations.detect { |d| d.device.containsi("midi through") };
			if(port.isNil) { "VisualizerMIDI: there is no Midi Through port".warn; ^this };
			out = MIDIOut(0, port.uid);
			out.latency = 0    // otherwise everything comes 0.2 s late
		};
		functions = (
			noteOn: { |source, channel, note, velocity|
				if(this.isTrack(source, channel)) { out.noteOn(channel, note, velocity) } },
			noteOff: { |source, channel, note, velocity|
				if(this.isTrack(source, channel)) { out.noteOff(channel, note, velocity) } },
			control: { |source, channel, number, value|
				if(controls.includes(number) and: { seqtrakMIDI.isSeqtrak(source) }) { out.control(channel, number, value) } }
		);
		functions.keysValuesDo { |type, f| MIDIIn.addFuncTo(type, f) };
		16.do { |n| this.punch(n, false) }    // in case one was held when SuperCollider was restarted
	}

	isTrack { |source, channel| ^channel < 11 and: { seqtrakMIDI.isSeqtrak(source) } }

	// A note for as long as a punch-in is active. number: 0 to 3 on the drum page, 8 to 11 on the other one,
	// 4 to 7 and 12 to 15 for the master, without and with Shift.
	punch { |number, on|
		out !? { if(on) { out.noteOn(punchChannel, number, 127) } { out.noteOff(punchChannel, number, 0) } }
	}

	// A master effect knob that is moved from elsewhere: the SEQTRAK only tells about its own.
	knob { |number, value| out !? { if(controls.includes(number)) { out.control(0, number, value) } } }

	// The eight controls of the VJ channel, CC 20 to 27
	vj { |i, value| out !? { out.control(vjChannel, 20 + i, value) } }

	free { functions !? { functions.keysValuesDo { |type, f| MIDIIn.removeFuncFrom(type, f) } }; functions = nil }
}
