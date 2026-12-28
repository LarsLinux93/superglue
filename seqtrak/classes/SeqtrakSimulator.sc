// Stands in for the device, for tests and for building TouchOSC pages without it.
//     x = Seqtrak.new; SeqtrakSimulator(x); SeqtrakOSC(x);
SeqtrakSimulator {
	var <seqtrak, <memory, <log, <>silent = false;
	var <>scenes;    // 16 times 33 bytes, or empty
	var <patterns, clipboard, cleared = 0, shorter;    // shorter: track, end and time after a length has changed. drums: step -> 7 bytes, others: a list of 8 bytes

	*new { |seqtrak| ^super.newCopyArgs(seqtrak).init }

	init {
		memory = IdentityDictionary.new; log = List.new;
		seqtrak.table.params.do { |p|
			memory[p.address] = p.encode(case { p.isText } { "Sim" } { p.isEffectType } { seqtrak.table.slotTypes[p.slot].last } { p.value.min })
		};
		patterns = { |t| { if(t < 7) { IdentityDictionary.new } { List.new } } ! 6 } ! 11;
		scenes = [] ! 16;
		seqtrak.send = { |bytes| this.receive(bytes) };
	}

	receive { |bytes|
		var b = Array.newFrom(bytes).collect { |x| x & 255 }, address;
		log.add(b);
		if(silent) { ^this };
		if(b == [16rFA]) { memory[this.live("playing")] = [1]; ^this };
		address = b[6] << 16 | (b[7] << 8) | b[8];
		if(this.note(b[2], b[6], b[7], b[8], if(b.size > 10) { b.copyRange(9, b.size - 2) } { [] })) { ^this };
		// Like the device: no recording while stopped.
		if(b[2] == 16r10 and: { address == this.live("recording") } and: { memory[this.live("playing")] == [0] }) { ^this };
		if(b[2] == 16r10 and: { address == this.live("playing") }) { memory[this.live("recording")] = [0] };
		if(b[2] == 16r10) { this.write(address, b.copyRange(9, b.size - 2)) } { this.report(address) }
	}

	// Notes. Everything but clearing and copying works on the selected pattern.
	selected { |t| ^patterns[t][memory[seqtrak.table.at("/seqtrak/track/" ++ (t + 1) ++ "/pattern_select").address][0]] }
	note { |command, a, b, c, data|
		var t = b & 15, address = a << 16 | (b << 8) | c, late = Main.elapsedTime - cleared > 0.01;
		case
		{ a == 16r71 and: { command == 16r30 } and: { b == 16r40 } } { this.answer(address, scenes[c]) }
		{ a == 16r70 and: { command == 16r30 } } {
			var step = if(t < 7) { this.selected(t)[c] };
			if(t < 7) { this.answer(address, switch(b >> 4, 4, { step !? { step.keep(6) } ? [] }, 6, { step !? { [step[6]] } ? [] }, { [] })) }
		}
		{ a == 16r70 } {
			var steps = this.selected(t);
			switch(b >> 4,
				0, { if(late) { steps[data[0]] = [data[1], data[2], 0, 60, data[3], data[4], 0] } },
				1, { steps[data[0]] !? { |s| s[(0: 3, 1: 1, 3: 2, 4: 6)[c]] = data[1] } },
				2, { steps.removeAt(data[0]) })
		}
		{ a == 16r75 } { this.answer(address, this.selected((b >> 4) + 7)[(b & 15) << 7 | c] ? []) }
		{ a == 16r72 } {
			// Right after its length has changed, a synth that plays refuses notes behind the old end.
			var refused = shorter.notNil and: { shorter[0] == ((b >> 4) + 7) } and: { (data[0] << 7 | data[1]) >= (shorter[1] * 120) } and: { Main.elapsedTime - shorter[2] < 0.1 } and: { memory[this.live("playing")] == [1] };
			if(late and: { refused.not }) { var list = this.selected((b >> 4) + 7); list.add(data); list.sort { |x, y| (x[0] << 7 | x[1]) < (y[0] << 7 | y[1]) } }
		}
		{ a == 1 and: { b >> 4 == 1 } and: { c == 16r37 } } { patterns[t][data[0]].clear; cleared = Main.elapsedTime }
		{ a == 16r77 and: { c == 16r20 } } { clipboard = [patterns[data[0]][data[1]].deepCopy, memory[this.length(data)]] }
		{ a == 16r77 and: { c == 16r21 } } { patterns[data[0]][data[1]] = clipboard[0].deepCopy; memory[this.length(data)] = clipboard[1] }
		{ ^false };
		^true
	}
	length { |place| ^seqtrak.table.at("/seqtrak/track/" ++ (place[0] + 1) ++ "/pattern_" ++ (place[1] + 1) ++ "_step").address }
	answer { |address, data|
		SystemClock.sched(0.002, {
			seqtrak.sysex(Int8Array.newFrom([16rF0, 16r43, 16r10, 16r7F, 16r1C, 16r0C, address >> 16, address >> 8 & 127, address & 127] ++ data ++ [16rF7]));
			nil
		})
	}

	live { |name| ^seqtrak.table.at("/seqtrak/live/" ++ name).address }

	startOf { |address| while { memory[address].isNil } { address = address - 1 }; ^address }

	write { |address, data|
		var start = this.startOf(address), t = (address >> 8 & 127) - 16r50, end;
		if(address >> 16 == 16r30 and: { t.inclusivelyBetween(7, 10) } and: { (address & 127).inclusivelyBetween(16r16, 16r20) }) {
			end = memory[start]; if(end != data) { shorter = [t, (end[0] << 7 | end[1]).min(data[0] << 7 | data[1]), Main.elapsedTime] }
		};
		if(seqtrak.table.atAddress(start).isText) {
			if(data.size == 1) { memory[start] = memory[start].copy.put(address - start, data[0]) }    // like the device
		} { memory[start] = data }
	}

	// Texts are answered one byte at a time, everything else whole.
	report { |address|
		var p = seqtrak.table.atAddress(address), data = memory[address], start = address;
		if(p.isNil) {
			start = this.startOf(address);
			data = memory[start]
		};
		if(p.isNil or: { p.isText }) { data = [data[address - start]] };
		SystemClock.sched(0.002, {
			seqtrak.sysex(Int8Array.newFrom([16rF0, 16r43, 16r10, 16r7F, 16r1C, 16r0C, address >> 16, address >> 8 & 127, address & 127]
				++ data ++ [16rF7]));
			nil
		})
	}

	// Something is changed on the device itself.
	turn { |path, raw|
		var p = seqtrak.table.at(path);
		memory[p.address] = p.encode(raw);
		this.report(p.address)
	}
}
