// The SEQTRAK: the current value of its parameters, and the only place that sends to it.
// The device holds the truth. A value that is set here is read back shortly after.
//
// Dependants get: update(seqtrak, \value, param, raw, source). source is whatever was given to set,
// or \device. Changes of an effect type also announce its parameters again, as their meaning changes.
// Also: update(seqtrak, \sound, track) when a track gets another sound, and \loading, true or false, around another project.
Seqtrak {
	classvar <>gap = 0.004, <>timeout = 0.5, <>settle = 0.3;
	var <table, <>send, values, writes, reads, readSet, waiting, written, texts, running = false, reloads, expected, readBacks, due, guarded;
	var <readingBack = false;    // true while a value arrives that was asked for after our own change
	var loading = false, probe, sifting = 0, live, urgent;    // loading: it opens another project and doesn't answer for some seconds
	var <watchers;    // functions that say whether a parameter is being shown somewhere
	var <>onSilence;    // called when a parameter doesn't answer twice
	var <>onAnswer;    // called with every address and its data, also those that aren't parameters
	var <>onTick, <ticks = -1;    // called 24 times per quarter note, with the ticks since the last start

	// send: a function that sends an Int8Array to the device
	*new { |table, send| ^super.new.init(table ?? { SeqtrakTable.new }, send) }

	init { |argTable, argSend|
		table = argTable; send = argSend;
		values = IdentityDictionary.new; written = IdentityDictionary.new; waiting = IdentityDictionary.new; texts = IdentityDictionary.new;
		writes = List.new; probe = table.at("/seqtrak/project/tempo"); live = IdentitySet.newFrom(table.under("/seqtrak/live"));
		table.under("/seqtrak");    // it remembers the list, which takes too long to make while something plays
		urgent = IdentitySet[table.at("/seqtrak/project/solo_track")];
		(1..11).do { |t| ["pattern_select", "mute", "volume"].do { |n| urgent.add(table.at("/seqtrak/track/" ++ t ++ "/" ++ n)) } };
		reads = SeqtrakQueue.new; readSet = IdentitySet.new;
		watchers = List.new; reloads = Dictionary.new; expected = IdentityDictionary.new; readBacks = IdentitySet.new; due = IdentityDictionary.new; guarded = IdentitySet.new;
	}

	isWatched { |p| ^watchers.any { |f| f.(p) } }

	param { |p| ^if(p.isKindOf(SeqtrakParam)) { p } { table.at(p) } }
	get { |p| ^values[this.param(p)] }

	// The description that applies now. nil: an effect parameter without a known use.
	valueOf { |p| ^if(p.effectNumber == 0) { p.value } { table.effectValue(p, values[p.typeParam]) } }

	norm { |p|
		var raw = values[p], v, types;
		if(raw.isNil or: { p.isText }) { ^nil };
		if(p.isEffectType) {
			types = table.slotTypes[p.slot];
			^(types.indexOf(raw) ? 0) / (types.size - 1).max(1)
		};
		v = this.valueOf(p);
		^v !? { v.norm(raw) }
	}

	text { |p|
		var raw = values[p];
		if(raw.isNil) { ^nil };
		if(p.isText) { ^raw };
		if(p.isEffectType) { ^table.effectName(raw) };
		^this.valueOf(p) !? { |v| v.text(raw) } ? ""
	}

	// The name of an effect parameter, which depends on the type.
	name { |p| ^this.valueOf(p) !? { |v| v.name } ? "" }

	// Returns the value that was used, or nil if this can't be set.
	set { |p, raw, source|
		p = this.param(p);
		if(p.isNil or: { p.writable.not }) { ^nil };
		if(p.isOwn) {
			raw = p.value.clip(raw);
			if(values[p] != raw) { this.store(p, raw, source); p.action.value(raw) };
			^raw
		};
		if(p.isText) {
			if(raw.isKindOf(String).not and: { raw.isKindOf(Symbol).not }) { ^nil };
			raw = raw.asString.select { |c| c.ascii.inclusivelyBetween(32, 126) }.keep(p.maxChars)
		} {
			if(raw.isNumber.not or: { raw.isNaN }) { ^nil };
			if(p.isEffectType) {
				raw = raw.clip(0, 16383).round.asInteger;
				if(table.slotTypes[p.slot].includes(raw).not) { ^nil }
			} {
				var v = this.valueOf(p);
				if(v.isNil) { ^nil };
				raw = v.clip(raw)
			}
		};
		if(values[p] == raw) { ^raw };
		expected.removeAt(p);
		if(writes.includes(p).not) { writes.add(p) };
		written[p] = (written[p] ? 0) + 1;    // until it is read back, the device's answers are out of date
		this.store(p, raw, source);
		this.run;
		^raw
	}

	// For a change that has to arrive before the next note: it doesn't wait in line.
	setNow { |p, raw, source|
		p = this.param(p);
		raw = this.set(p, raw, source);
		if(raw.notNil and: { p.isText.not } and: { writes.includes(p) }) {
			writes.remove(p);
			this.readBack(p);
			this.sendParam(16r10, p, p.encode(raw))
		};
		^raw
	}

	// Writes a value even if it seems to be there already: a control may have changed it without telling.
	// It has to arrive, see expect. inLine: with the usual gap between two messages.
	resend { |p, raw, inLine = false, tries = 4|
		written[p] = (written[p] ? 0) + 1;
		writes.remove(p);
		this.store(p, raw);
		expected[p] = [raw, tries];
		if(inLine) { writes.add(p); ^this.run };
		this.readBack(p);
		this.sendParam(16r10, p, p.encode(raw))
	}

	// If the value that was just sent isn't there when it is read back, it is sent again, a few times.
	expect { |p| if(written[p].notNil) { expected[p] = [values[p], 4] } }
	// Something else changes them from now on.
	unexpect { |list| list.do { |p| expected.removeAt(p); if(writes.includes(p)) { writes.remove(p); this.readBack(p) } } }

	setNorm { |p, norm, source|
		var v, types;
		p = this.param(p);
		if(p.isNil or: { p.isText } or: { norm.isNumber.not } or: { norm.isNaN }) { ^nil };
		if(p.isEffectType) {
			types = table.slotTypes[p.slot];
			^this.set(p, types[(norm.clip(0.0, 1.0) * (types.size - 1)).round.asInteger], source)
		};
		v = this.valueOf(p);
		^v !? { this.set(p, v.unnorm(norm), source) }
	}

	// Ask the device. The answers arrive as updates. What plays comes first, then effect types, as the rest needs them.
	read { |list|
		list = list.asArray.reject { |p| p.isOwn or: { readSet.includes(p) } };
		if(list.size > 1) {
			var parts = { List.new } ! 3;
			list.do { |p| parts[this.urgency(p)].add(p) };
			list = parts.flat
		};
		list.do { |p| readSet.add(p); reads.add([p, 0]) };
		this.run
	}

	urgency { |p| ^if(urgent.includes(p)) { 0 } { if(p.isEffectType) { 1 } { 2 } } }

	// While a control moves these settings, the device reports where they are. That isn't their value: keep the one from before.
	guard { |list| guarded.addAll(list) }
	unguard { |list| guarded.removeAll(list) }

	cancelReads { |keep| // keep: a function that says which parameters are still wanted
		reads = SeqtrakQueue(reads.asArray.select { |r| var k = keep.(r[0]); if(k.not) { readSet.remove(r[0]) }; k })
	}

	forget { |list| list.do { |p| if(writes.includes(p).not) { values.removeAt(p); expected.removeAt(p) } } }
	pending { ^writes.size + reads.size + waiting.size + sifting }

	run {
		if(running.not) {
			running = true;
			SystemClock.sched(0, {
				var more = true;
				// One message that fails doesn't stop the others. Only here: inside a try, an error deep in nested functions takes all memory.
				try { more = this.step } { |e| e.reportError };
				if(more) { gap } { running = false; nil }
			})
		}
	}

	step {
		var now = Main.elapsedTime, item;
		if(writes.notEmpty) {
			item = writes.removeAt(0);
			this.readBack(item);    // before it is sent: if that fails, the value of the device comes back
			if(item.isText) {
				// Names are only accepted one byte per message. All of it, so nothing of an older name remains.
				item.encode(values[item]).do { |b, i|
					SystemClock.sched(i * gap, { this.sendParam(16r10, item, [b], i); nil })
				}
			} {
				// Starting is an ordinary MIDI message, everything else a parameter. It only records while it plays.
				if(item.path == '/seqtrak/live/playing' and: { values[item] == 1 }) { send.value(Int8Array[-6]) } {
					this.sendParam(16r10, item, item.encode(values[item]))
				}
			};
			^true
		};
		// Keep a limited number of questions open, so a silent device isn't flooded.
		if(this.isLoading.not and: { reads.notEmpty } and: { waiting.size < 16 }) {
			item = reads.next;
			waiting[item[0]] = [now, item[1]];
			if(item[0].isText) { texts[item[0].address] = [item[0], List.new] };
			this.sendParam(16r30, item[0], []);
			^true
		};
		waiting.keys.do { |p|
			var w = waiting[p];
			if(now - w[0] > timeout) {
				waiting.removeAt(p);
				if(w[1] == 0) { reads.add([p, 1]) } { readSet.remove(p); SystemClock.sched(0, { onSilence.value(p); nil }) }
			}
		};
		^(reads.notEmpty or: { waiting.notEmpty })
	}

	readBack { |p|
		var wait = settle + if(p.isText) { p.size * gap } { 0 }, running = due[p].notNil;
		due[p] = Main.elapsedTime + wait;
		if(running) { ^this };
		SystemClock.sched(wait, {
			var left = due[p] - Main.elapsedTime;
			// Only after the last of a series of changes.
			if(left > 0.001) { left } {
				due.removeAt(p); written.removeAt(p);
				if(p.isEffectType) { this.forget(p.siblings); this.read(p.siblings) };
				readBacks.add(p);
				this.read([p]);
				nil
			}
		})
	}

	sendParam { |command, p, data, byte = 0| this.sendRaw(command, p.address + byte, data) }
	// command: 16r10 sets, 16r30 asks. For addresses that aren't parameters, such as notes.
	sendRaw { |command, address, data|
		send.value(Int8Array.newFrom([16rF0, 16r43, command, 16r7F, 16r1C, 16r0C, address >> 16, address >> 8 & 127, address & 127] ++ data ++ [16rF7]))
	}

	// The device answers a request for a text with a single byte, so ask for one after the other up to its end.
	textByte { |address, byte|
		var p = texts[address][0], bytes = texts[address][1], w = waiting[p];
		texts.removeAt(address);
		if(w.isNil) { ^this };
		bytes.add(byte);
		if(bytes.size < p.size and: { p.endsText(bytes).not }) {
			waiting[p] = [Main.elapsedTime, w[1]];
			texts[p.address + bytes.size] = [p, bytes];
			this.sendParam(16r30, p, [], bytes.size)
		} { this.answer(p, bytes.asArray) }
	}

	store { |p, raw, source|
		var old = values[p];
		if(old == raw) { ^this };
		values[p] = raw;
		this.changed(\value, p, raw, source);
		if(p.isEffectType) {
			// Changed on the device: it also loaded new parameter values.
			if(old.notNil and: { source == \device }) { this.forget(p.siblings); this.read(p.siblings) };
			p.siblings.do { |s| values[s] !? { |v| this.changed(\value, s, v, \device) } }
		}
	}

	// --- from the device ---

	sysex { |bytes|
		var p, data, address;
		bytes = Array.newFrom(bytes).collect { |b| b & 255 };
		if(bytes.size < 10 or: { bytes.keep(6) != [16rF0, 16r43, 16r10, 16r7F, 16r1C, 16r0C] }) { ^this };
		address = bytes[6] << 16 | (bytes[7] << 8) | bytes[8];
		data = if(bytes.size > 10) { bytes.copyRange(9, bytes.size - 2) } { [] };    // empty: there is nothing
		onAnswer.value(address, data);
		if(data.size == 1 and: { texts[address].notNil }) { ^this.textByte(address, data[0]) };
		p = table.atAddress(address);
		if(p.isNil or: { data.size != p.size }) { ^this };
		this.answer(p, data)
	}

	answer { |p, data|
		var old = values[p], wanted, own;
		if(waiting.removeAt(p).notNil) { readSet.remove(p) };
		if(guarded.includes(p)) { ^this };
		// Our own newer value is still on its way: this one is out of date.
		if(written[p].notNil) { ^this };
		if(this.isLoading and: { p === probe }) { this.loaded };
		wanted = expected.removeAt(p);
		if(wanted.notNil and: { wanted[1] > 0 } and: { p.decode(data) != wanted[0] }) { ^this.resend(p, wanted[0], true, wanted[1] - 1) };
		own = readBacks.includes(p); readBacks.remove(p);
		if(own) { readingBack = true; SystemClock.sched(0, { readingBack = false; nil }) };    // also if a follower fails
		this.store(p, p.decode(data), \device); readingBack = false;
		// Recording ends with playing.
		if(p.path == '/seqtrak/live/playing') { this.read([this.param("/seqtrak/live/recording")]) };
		// Another project: everything else is out of date.
		if(p.path == '/seqtrak/live/project' and: { old.notNil } and: { old != values[p] }) { guarded.clear; this.unexpect(expected.keys.asArray); this.load }
	}

	// Questions that it gets while it opens a project are lost. So only one is asked again and again until it answers, and then everything.
	load {
		var end = Main.elapsedTime + 20, mine = Object.new;
		loading = mine; this.cancelReads { false };
		waiting.keys.do { |p| readSet.remove(p) }; waiting.clear; texts.clear;
		this.changed(\loading, true);
		SystemClock.sched(0, {
			case { loading !== mine } { nil } { Main.elapsedTime > end } { this.loaded; nil } { this.sendParam(16r30, probe, []); 0.1 }
		})
	}
	loaded { loading = false; this.read(urgent.select { |p| this.isWatched(p) }); this.reload("/seqtrak", 0); this.changed(\loading, false) }
	isLoading { ^loading != false }

	control { |channel, number, value|
		var c = table.control(channel, number), p;
		if(c.isNil) { ^this };
		if(c[0]) {
			p = table.at(c[1]);
			if(p.notNil and: { written[p].isNil } and: { guarded.includes(p).not }) { this.store(p, p.value.clip(value), \device) }
		} { this.reload(c[1]) }
	}

	// Its clock also runs while it is stopped. The first tick after a start is the first beat.
	tick { ticks = ticks + 1; onTick.value(ticks) }
	started { ticks = -1 }

	// A new sound on one track.
	program { |channel|
		var path = "/seqtrak/track/" ++ (channel + 1);
		if(channel > 10) { ^this };
		this.restartTexts(path ++ "/");
		this.changed(\sound, channel + 1); this.reload(path)
	}

	// Names come letter by letter. One that is half read would go on with the letters of the new sound, so it starts again.
	restartTexts { |path|
		var list = texts.values.collect(_[0]).asArray.select { |p| p.path.asString.beginsWith(path) };
		if(list.isEmpty) { ^this };
		texts.keys.asArray.do { |address| if(list.includes(texts[address][0])) { texts.removeAt(address) } };
		list.do { |p| waiting.removeAt(p); readSet.remove(p) };
		SystemClock.sched(0.2, { this.read(list); nil })
	}

	// These values may be out of date: read what is shown somewhere, forget the rest.
	// Many knob messages in a row lead to one reading, shortly after the last.
	reload { |path, wait = 0.2|
		var stamp = Main.elapsedTime;
		reloads[path] = stamp;
		SystemClock.sched(wait, {
			if(reloads[path] == stamp) {
				reloads.removeAt(path);
				this.sift(table.under(path))
			};
			nil
		})
	}
	// A project has 13000 settings. They are looked through in small parts, as notes, the clock and the controls go on meanwhile.
	sift { |list|
		var i = 0, wanted = List.new;
		sifting = sifting + 1;
		SystemClock.sched(0, {
			var end = Main.elapsedTime + 0.004, gone = List.new;
			sifting = sifting - 1;    // first, so that an error doesn't leave it counted
			while { i < list.size and: { Main.elapsedTime < end } } {
				list.copyRange(i, i + 49).do { |p|
					case
					{ live.includes(p) } { }
					// Effect types are read and not forgotten: everything else depends on them.
					{ p.isEffectType or: { this.isWatched(p) } } { wanted.add(p) }
					// What is on its way to the device is known, and so is what a control moves for a while.
					{ written[p].isNil and: { guarded.includes(p).not } } { gone.add(p) }
				};
				i = i + 50
			};
			this.forget(gone);
			// The pause counts from now, not from when this part was due: otherwise it gets later and later, and everything else with it.
			if(i < list.size) { sifting = sifting + 1; Main.elapsedTime - thisThread.seconds + 0.003 } { this.read(wanted); nil }
		})
	}
}
