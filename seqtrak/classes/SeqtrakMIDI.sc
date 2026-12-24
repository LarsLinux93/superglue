// Connects a Seqtrak to SuperCollider's MIDI. The caller chooses the output and has initialised MIDIClient.
SeqtrakMIDI {
	var <seqtrak, <out, functions, sources;

	*new { |seqtrak, out| ^super.newCopyArgs(seqtrak, out).init }

	init {
		sources = IdentityDictionary.new;
		seqtrak.send = { |bytes| out.sysex(bytes) };
		// SysEx names its device, controls and programs don't: other controllers may share the input.
		functions = (
			sysex: { |source, bytes| seqtrak.sysex(bytes) },
			control: { |source, channel, number, value| if(this.isSeqtrak(source)) { seqtrak.control(channel, number, value) } },
			program: { |source, channel, value| if(this.isSeqtrak(source)) { seqtrak.program(channel) } }
		);
		functions.keysValuesDo { |type, f| MIDIIn.addFuncTo(type, f) };
		seqtrak.read(seqtrak.table.under("/seqtrak/live"));    // to notice later when the project changes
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
