// Sends the visualizer what it needs to follow the music: the SEQTRAK's notes and its master effect controls,
// and which punch-in effects are held. It answers with the level of the sound: CC 30, and CC 31 to 33 for bass, mids and highs, on channel 15.
// Not what these change, nor clock, SysEx, other controls or anything the APC64 plays.
// The APC64's Custom mode is for the visualizer alone, which reads it from the port "APC64 Custom" itself.
// It uses Linux's built-in "Midi Through" port, which every program can read and nothing else here uses.
VisualizerMIDI {
	classvar <controls = #[102, 103, 104, 105, 106];    // master effect 1 (three), 2 and 3
	classvar <vjChannel = 14;    // from 0, so 15 on the outside: everything that is only for the visuals. The SEQTRAK's tracks are on 0 to 10
	var <seqtrakMIDI, <out, functions, input;
	var <>onLevel;    // the visualizer measured the sound: 0 to 127
	var <>onBand;    // and what it is made of: 0 to 2 for bass, mids and highs, 0 to 127

	// out: something else than the port, for tests, and input: the number of its source
	*new { |seqtrakMIDI, out, input| ^super.newCopyArgs(seqtrakMIDI, out, nil, input).init }

	init {
		if(out.isNil) {
			var port = MIDIClient.destinations.detect { |d| d.device.containsi("midi through") };
			if(port.isNil) { "VisualizerMIDI: there is no Midi Through port".warn; ^this };
			out = MIDIOut(0, port.uid);
			out.latency = 0;    // otherwise everything comes 0.2 s late
			// The visualizer answers on the same port. What is sent here comes back too, so only the level is taken from it.
			MIDIClient.sources.detect { |s| s.device.containsi("midi through") } !? { |s| input = s.uid; MIDIIn.connect(0, s) }
		};
		functions = (
			noteOn: { |source, channel, note, velocity|
				if(this.isTrack(source, channel)) { out.noteOn(channel, note, velocity) } },
			noteOff: { |source, channel, note, velocity|
				if(this.isTrack(source, channel)) { out.noteOff(channel, note, velocity) } },
			control: { |source, channel, number, value|
				if(source == input and: { channel == vjChannel }) {
					if(number == 30) { onLevel.value(value) };
					if(number.inclusivelyBetween(31, 33)) { onBand.value(number - 31, value) }
				};
				if(controls.includes(number) and: { seqtrakMIDI.isSeqtrak(source) } and: { seqtrakMIDI.isEcho(channel, number).not }) { out.control(channel, number, value) } }
		);
		functions.keysValuesDo { |type, f| MIDIIn.addFuncTo(type, f) };
		16.do { |n| this.punch(n, false) }    // in case one was held when SuperCollider was restarted
	}

	isTrack { |source, channel| ^channel < 11 and: { seqtrakMIDI.isSeqtrak(source) } }

	// A note for as long as a punch-in is active. number: 0 to 7 on the drum page, 8 to 15 on the other one.
	punch { |number, on|
		out !? { if(on) { out.noteOn(vjChannel, number, 127) } { out.noteOff(vjChannel, number, 0) } }
	}

	// A master effect knob that is moved from elsewhere: the SEQTRAK only tells about its own.
	knob { |number, value| out !? { if(controls.includes(number)) { out.control(0, number, value) } } }

	// The eight controls of the VJ channel, CC 20 to 27
	vj { |i, value| out !? { out.control(vjChannel, 20 + i, value) } }

	// Presses one of the 32 pads that stay on in the visuals' Custom mode, 0 to 31. The next press switches it off.
	pad { |number| out !? { out.noteOn(vjChannel, 16 + number, 127); out.noteOff(vjChannel, 16 + number, 0) } }

	free { functions !? { functions.keysValuesDo { |type, f| MIDIIn.removeFuncFrom(type, f) } }; functions = nil }
}
