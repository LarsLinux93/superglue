// Stands in for the device, for tests and for building TouchOSC pages without it.
//     x = Seqtrak.new; SeqtrakSimulator(x); SeqtrakOSC(x);
SeqtrakSimulator {
	var <seqtrak, <memory, <log, <>silent = false;

	*new { |seqtrak| ^super.newCopyArgs(seqtrak).init }

	init {
		memory = IdentityDictionary.new; log = List.new;
		seqtrak.table.params.do { |p|
			memory[p.address] = p.encode(case { p.isText } { "Sim" } { p.isEffectType } { seqtrak.table.slotTypes[p.slot].last } { p.value.min })
		};
		seqtrak.send = { |bytes| this.receive(bytes) };
	}

	receive { |bytes|
		var b = Array.newFrom(bytes).collect { |x| x & 255 }, address;
		log.add(b);
		if(silent) { ^this };
		if(b == [16rFA]) { memory[this.live("playing")] = [1]; ^this };
		address = b[6] << 16 | (b[7] << 8) | b[8];
		// Like the device: no recording while stopped.
		if(b[2] == 16r10 and: { address == this.live("recording") } and: { memory[this.live("playing")] == [0] }) { ^this };
		if(b[2] == 16r10 and: { address == this.live("playing") }) { memory[this.live("recording")] = [0] };
		if(b[2] == 16r10) { this.write(address, b.copyRange(9, b.size - 2)) } { this.report(address) }
	}

	live { |name| ^seqtrak.table.at("/seqtrak/live/" ++ name).address }

	startOf { |address| while { memory[address].isNil } { address = address - 1 }; ^address }

	write { |address, data|
		var start = this.startOf(address);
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
