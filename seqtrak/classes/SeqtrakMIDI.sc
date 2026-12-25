// Connects a Seqtrak to SuperCollider's MIDI. The caller chooses the output and has initialised MIDIClient.
// It sends to the SEQTRAK only, even if other devices are connected to the same output, and nothing while it is away.
// It can be plugged in at any time: its values are then read again.
SeqtrakMIDI {
	var <seqtrak, <out, <>finder, <connected = false, answered = false, looking = true, functions, sources, sent;

	// finder: a function that returns the SEQTRAK's destination or nil, for tests
	*new { |seqtrak, out, finder| ^super.newCopyArgs(seqtrak, out, finder).init }

	init {
		sources = IdentityDictionary.new; sent = IdentityDictionary.new;
		out.latency = 0;    // otherwise notes come 0.2 s late
		finder = finder ?? { { MIDIClient.list; MIDIClient.destinations.detect { |d| d.device.containsi("seqtrak") } } };
		seqtrak.send = { |bytes| if(connected) { if(bytes.size == 1) { out.start } { out.sysex(bytes) } } };    // a single byte is Start
		this.look;
		SystemClock.sched(1, { if(looking) { this.look; 1 } });
		// SysEx names its device, controls and programs don't: other controllers may share the input.
		functions = (
			sysex: { |source, bytes| seqtrak.sysex(bytes) },
			control: { |source, channel, number, value| if(this.isSeqtrak(source) and: { this.isEcho(channel, number).not }) { seqtrak.control(channel, number, value) } },
			program: { |source, channel, value| if(this.isSeqtrak(source)) { seqtrak.program(channel) } },
			sysrt: { |source, index|
				if((index == 8 or: { index == 10 }) and: { this.isSeqtrak(source) }) { if(index == 8) { seqtrak.tick } { seqtrak.started } } }
		);
		functions.keysValuesDo { |type, f| MIDIIn.addFuncTo(type, f) }
	}

	// Without a destination, notes would go to every device on this output.
	note { |channel, note, velocity|
		if(connected) { if(velocity > 0) { out.noteOn(channel, note, velocity) } { out.noteOff(channel, note, 0) } }
	}

	// channel from 0
	control { |channel, number, value| if(connected) { sent[channel << 7 | number] = Main.elapsedTime; out.control(channel, number, value) } }
	// The SEQTRAK repeats the controls that it gets. Those are not from its own knobs.
	isEcho { |channel, number| ^sent[channel << 7 | number] !? { |time| Main.elapsedTime - time < 0.25 } ? false }

	bend { |channel, value| if(connected) { out.bend(channel, value) } }    // 0 to 16383, 8192 is the middle

	// All sounds off, then all notes off, and the pitch bend back
	silence { if(connected) { 11.do { |channel| out.control(channel, 120, 0); out.control(channel, 123, 0); out.bend(channel, 8192) } } }

	look {
		var found = finder.value, project = seqtrak.param("/seqtrak/live/project");
		if(found.isNil) { connected = false; ^this };
		// Its number can change when it is plugged in again.
		if(connected.not or: { out.uid != found.uid }) {
			out.uid = found.uid; connected = true; answered = false;
			sources.clear;
			seqtrak.forget([project])
		};
		// It needs a moment to start, so ask until it answers. It may hold other values now.
		if(answered.not) {
			if(seqtrak.get(project).notNil) { answered = true; seqtrak.reload("/seqtrak") } {
				seqtrak.read(seqtrak.table.under("/seqtrak/live"))    // also to notice when the project changes
			}
		}
	}

	isSeqtrak { |source|
		if(sources[source].isNil) {
			var find = { MIDIClient.sources.detect { |s| s.uid == source } };
			var found = find.value ?? { MIDIClient.list; find.value };
			sources[source] = found.notNil and: { (found.device + found.name).containsi("seqtrak") };
		};
		^sources[source]
	}

	free { looking = false; functions.keysValuesDo { |type, f| MIDIIn.removeFuncFrom(type, f) }; seqtrak.send = nil }
}
