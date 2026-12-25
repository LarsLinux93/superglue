// Connects a Seqtrak to SuperCollider's MIDI. The caller chooses the output and has initialised MIDIClient.
// It sends to the SEQTRAK only, even if other devices are connected to the same output.
SeqtrakMIDI {
	var <seqtrak, <out, functions, sources, searched = -10;

	*new { |seqtrak, out| ^super.newCopyArgs(seqtrak, out).init }

	init {
		sources = IdentityDictionary.new;
		out.latency = 0;    // otherwise notes come 0.2 s late
		this.find;
		seqtrak.send = { |bytes| if(bytes.size == 1) { out.start } { out.sysex(bytes) } };    // a single byte is Start
		seqtrak.onSilence = seqtrak.onSilence.addFunc({ this.find });
		// SysEx names its device, controls and programs don't: other controllers may share the input.
		functions = (
			sysex: { |source, bytes| seqtrak.sysex(bytes) },
			control: { |source, channel, number, value| if(this.isSeqtrak(source)) { seqtrak.control(channel, number, value) } },
			program: { |source, channel, value| if(this.isSeqtrak(source)) { seqtrak.program(channel) } }
		);
		functions.keysValuesDo { |type, f| MIDIIn.addFuncTo(type, f) };
		seqtrak.read(seqtrak.table.under("/seqtrak/live"));    // to notice later when the project changes
	}

	// Its number can change when it is plugged in again.
	find {
		if(Main.elapsedTime - searched > 2) {
			searched = Main.elapsedTime;
			MIDIClient.list;
			sources.clear;
			MIDIClient.destinations.detect { |d| d.device.containsi("seqtrak") } !? { |d| out.uid = d.uid }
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

	free { functions.keysValuesDo { |type, f| MIDIIn.removeFuncFrom(type, f) }; seqtrak.send = nil }
}
