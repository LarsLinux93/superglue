// Connects an APC64 to SuperCollider's MIDI and keeps looking for it, so it can be plugged in at any time.
// It sends straight to the APC64's DAW port. But it also connects output 0 to it, so whatever else uses that
// output has to name its device too, as SeqtrakMIDI does: MIDIOut(0, uid), not MIDIOut(0).
APC64MIDI {
	var <apc, out, functions, sources, looking = true, tries = 0, shutdown;

	*new { |apc| ^super.newCopyArgs(apc).init }

	init {
		sources = IdentityDictionary.new;
		apc.send = { |bytes| out !? { this.transmit(bytes) } };
		functions = (
			sysex: { |source, bytes| if(this.port(source) == \daw) { apc.sysexIn(bytes) } },
			bend: { |source, channel, value| if(this.port(source) == \daw) { apc.bend(channel, value) } },
			noteOn: { |source, channel, note, velocity| this.note(source, channel, note, velocity) },
			noteOff: { |source, channel, note| this.note(source, channel, note, 0) },
			polytouch: { |source, channel, note, value|
				var port = this.port(source);
				if(port == \notes or: { port == \custom }) { apc.playedPressure(port, channel, note, value) }
			},
			control: { |source, channel, number, value|
				switch(this.port(source),
					\daw, { apc.control(channel, number, value) },
					\custom, { apc.playedControl(\custom, channel, number, value) })
			}
		);
		functions.keysValuesDo { |type, f| MIDIIn.addFuncTo(type, f) };
		SystemClock.sched(0, { if(looking) { this.look; 1 } });
		shutdown = {
			looking = false;
			// SuperCollider can hang if a message arrives while it closes MIDI.
			MIDIClient.sources.do { |s| if(s.device != "System") { try { MIDIIn.disconnect(0, s) } } };
			apc.release
		};
		ShutDown.objects.addFirst(shutdown);    // before SuperCollider closes MIDI
	}

	note { |source, channel, note, velocity|
		var port = this.port(source);
		if(port == \daw) { apc.noteOn(channel, note, velocity) } { if(port.notNil) { apc.playedNote(port, channel, note, velocity) } }
	}

	look {
		if(apc.connected.not) {
			// Its number can change each time it is plugged in.
			var found;
			MIDIClient.list;
			sources.clear;
			found = MIDIClient.destinations.detect { |d| d.name.contains("APC64 DAW") };
			if(found.isNil) { out = nil; ^this };
			// Linux only opens the port for sending once something is connected to it. Again after a while without
			// an answer, in case it was unplugged for a moment.
			if(out.isNil or: { out.uid != found.uid } or: { tries >= 5 }) {
				tries = 0;
				out = MIDIOut(0, found.uid);
				out.latency = 0;    // otherwise lights come 0.2 s late, and after later SysEx
				try { out.connect(found) }
			};
			tries = tries + 1
		};
		out !? { apc.check }
	}

	// \daw, \notes, \custom, or nil for everything else
	port { |source|
		var found = sources[source], name;
		if(found.isNil) {
			name = MIDIClient.sources.detect { |s| s.uid == source } !? { |s| s.name } ? "";
			found = case { name.contains("APC64 DAW") } { \daw } { name.contains("APC64 Notes") } { \notes }
				{ name.contains("APC64 Custom") } { \custom } { \other };
			sources[source] = found
		};
		^if(found == \other) { nil } { found }
	}

	transmit { |b|
		var status = b[0] & 240, channel = b[0] & 15;
		switch(status,
			16r90, { out.write(3, 16r90, channel, b[1], b[2]) },
			16rB0, { out.write(3, 16rB0, channel, b[1], b[2]) },
			16rE0, { out.write(3, 16rE0, channel, b[1], b[2]) },
			{ out.sysex(b) })
	}

	free {
		looking = false; ShutDown.remove(shutdown); apc.release;
		functions.keysValuesDo { |type, f| MIDIIn.removeFuncFrom(type, f) }
	}
}
