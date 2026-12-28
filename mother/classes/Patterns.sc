// Clears, brings back and doubles patterns on the SEQTRAK. The box only keeps what was cleared or replaced:
// for each track the last two, each with the place it came from. Tracks count from 1, slots from 0.
//
// The SEQTRAK only reads and writes the selected pattern of a track. To reach another one, it is selected for a moment
// while the SEQTRAK is stopped or the track is muted. Otherwise it is copied over the pattern that plays, just after a step,
// and that one is written back before the next step. If there are too many notes for that, the answer is \playing.
//
// Notes go to whichever pattern is selected. So when something selects another one meanwhile, or opens another project,
// nothing more is sent, and the answer is \unequal. The old pattern was put aside before.
//
// Nothing is changed before the old pattern has been read completely. done is called with what happened:
// \cleared \restored \copied \doubled, or \empty \nothing \longest \same \busy \playing \unread \locks \unequal
Patterns {
	classvar <>gap = 0.002, <>timeout = 0.25, <>longest = 128;
	classvar <>portion = 48;    // questions between two steps
	classvar <>open = 16;    // questions at a time. Too many answers at once push clock ticks and notes out of the MIDI input.
	var <seqtrak, <isPlaying, lost, <busy, answers;
	var place, project;    // the track, its selected pattern and the one that is selected for a moment, and the project, that an edit began with
	var own;    // the pattern that plays, while another one is reached through its place
	var wanted, tooMany = false, started, <>slowest = 0;    // the longest time between two steps that was used, in seconds
	var <>onChange;    // called when a pattern was put aside or brought back

	*new { |seqtrak, isPlaying| ^super.newCopyArgs(seqtrak, isPlaying).init }
	init {
		lost = IdentityDictionary.new;
		seqtrak.onAnswer = seqtrak.onAnswer.addFunc({ |address, data| if(answers.notNil and: { wanted.includes(address) }) { answers[address] = data } })
	}

	// What was put aside on a track: the newest first.
	lost { |t|
		var n = this.project;
		if(lost[n].isNil) { lost[n] = { [] } ! 11 };
		^lost[n][t - 1]
	}
	setLost { |t, list| this.lost(t); lost[this.project][t - 1] = list.keep(2); onChange.value(t) }
	project { ^project ?? { this.projectNow } }
	projectNow { ^seqtrak.get("/seqtrak/live/project") ? -1 }
	isSame { ^place.isNil or: { place.drop(1).includes(this.selected(place[0])) and: { project == this.projectNow } } }

	param { |t, path| ^seqtrak.table.at("/seqtrak/track/" ++ t ++ "/" ++ path) }
	selected { |t| ^seqtrak.get(this.param(t, "pattern_select")) }

	// --- what the buttons do ---

	clear { |t, slot, done|
		this.run(t, slot, done, { |old|
			if(old[\events].isEmpty) { \empty } {
				this.setLost(t, [old] ++ this.lost(t));
				this.erase(t, slot);
				\cleared
			}
		})
	}

	// level 0 = the newest. slot nil: where it came from.
	restore { |t, level, slot, done|
		var item = this.lost(t)[level];
		if(item.isNil) { ^done.value(\nothing) };
		slot = slot ? item[\slot];
		this.run(t, slot, done, { |old|
			var rest = this.lost(t).reject { |i| i === item };
			// Until it is there for certain, both are kept.
			this.setLost(t, [item, old]);
			if(this.put(t, slot, item)) {
				this.setLost(t, if(old[\events].isEmpty) { rest } { [old] ++ rest });
				\restored
			} { \unequal }
		})
	}

	// Another copy of the pattern that plays
	copy { |t, slot, done|
		var from = this.selected(t);
		if(from == slot) { ^done.value(\same) };
		this.run(t, slot, done, { |old|
			if(old[\events].notEmpty) { this.setLost(t, [old] ++ this.lost(t)) };
			this.send(16r77, 1, 16r20, [t - 1, from]); this.pause(0.02);
			this.send(16r77, 1, 16r21, [t - 1, slot]); this.pause(0.02);
			\copied
		})
	}

	// Plays the pattern twice in a row, up to 8 bars. The first half stays as it is.
	double { |t, slot, done|
		this.run(t, slot, done, { |old|
			var length = old[\length], new = old.copy;
			case
			{ old[\events].isEmpty } { \empty }
			{ length >= longest } { \longest }
			{
				new[\length] = (length * 2).min(longest);
				new[\events] = old[\events] ++ this.shift(t, old[\events], length, new[\length]);
				this.setLost(t, [old] ++ this.lost(t));
				if(own.notNil) { if(this.put(t, slot, new)) { \doubled } { \unequal } } {
					this.write(t, new[\events].drop(old[\events].size));
					this.setLength(t, slot, new[\length]);
					if(this.isThere(t, slot, new)) { \doubled } { \unequal }
				}
			}
		})
	}

	shift { |t, events, steps, end|
		^if(t < 8) { events.collect { |e| e.copy.put(0, e[0] + steps) }.select { |e| e[0] < end } } {
			events.collect { |e| var time = (e[0] << 7 | e[1]) + (steps * 120); e.copy.put(0, time >> 7).put(1, time & 127) }
				.select { |e| (e[0] << 7 | e[1]) < (end * 120) }
		}
	}

	// --- one at a time, on the selected pattern ---

	run { |t, slot, done, action|
		var now = this.selected(t), away = now != slot, live;
		if(busy.notNil) { ^done.value(\busy) };
		if(now.isNil) { ^done.value(\unread) };
		live = away and: { isPlaying.value } and: { (seqtrak.get(this.param(t, "mute")) ? 0) == 0 };
		busy = t; place = [t, now, if(live) { now } { slot }]; project = this.projectNow;
		{
			var result;
			try {
				var old;
				if(live) { own = this.read(t, now) } { if(away) { this.select(t, slot) } };
				old = if(live.not or: { own.notNil and: { own[\locks].not } }) { this.read(t, slot) };
				result = case
				{ tooMany } { \playing }
				{ old.isNil or: { this.isSame.not } } { \unread }
				{ old[\locks] } { \locks }    // these can't be written back yet
				{ action.value(old) }
			} { |e| e.reportError; result = \unread };
			if(live) { if(this.isOwnBack(t).not) { result = \unequal } } { if(away) { this.select(t, now) } };
			answers = nil; own = nil; tooMany = false; busy = nil; place = nil; project = nil;
			seqtrak.read([this.param(t, "pattern_" ++ (slot + 1) ++ "_step"), this.param(t, "pattern_select")]);    // it may have another length now, and the wrong one may have been read
			done.value(result)
		}.fork(SystemClock)
	}

	// At least this long. A plain wait gets shorter when the program is late.
	pause { |seconds|
		var end = Main.elapsedTime + seconds;
		while { Main.elapsedTime < end } { 0.002.wait }
	}
	send { |a, b, c, data| if(this.isSame) { seqtrak.sendRaw(16r10, a << 16 | (b << 8) | c, data) } }
	select { |t, slot| this.send(16r30, 16r50 + t - 1, 16r0F, [slot]); this.pause(0.03) }
	erase { |t, slot| this.send(1, 16r10 + t - 1, 16r37, [slot]); this.pause(0.015) }    // notes written sooner get lost
	setLength { |t, slot, steps| this.send(16r30, 16r50 + t - 1, 16r16 + (slot * 2), [steps >> 7, steps & 127]) }

	put { |t, slot, item|
		if(own.notNil) { ^this.putThrough(t, slot, item) };
		this.erase(t, slot);
		this.write(t, item[\events]);
		this.setLength(t, slot, item[\length]);
		^this.isThere(t, slot, item)
	}

	isThere { |t, slot, item|
		var now;
		this.pause(0.02);
		now = this.read(t, slot);
		^now.notNil and: { now[\length] == item[\length] } and: { this.sorted(now[\events]) == this.sorted(item[\events]) }
	}
	sorted { |events| ^events.collect { |e| e.collect { |b| (b + 128).asAscii }.join }.sort }

	// Drums: [step, note, velocity, ratchet, microtiming, gate (2 bytes), probability]. Others: the 8 bytes of the SEQTRAK.
	write { |t, events| this.messages(t, events).do { |m| this.send(*m); this.pause(gap) } }
	messages { |t, events|
		var list = List.new;
		events.do { |e|
			if(t < 8) {
				list.add([16r70, t - 1, 0, e.at([0, 1, 2, 5, 6])]);
				[[0, 4, 60], [3, 3, 0], [4, 7, 0]].do { |x|
					if(e[x[1]] != x[2]) { list.add([16r70, 16r10 + t - 1, x[0], [e[0], e[x[1]]]]) }
				}
			} { list.add([16r72, t - 8 << 4, 0, e]) }
		};
		^list
	}

	// --- through the place of the pattern that plays, between two steps ---

	// Waits for a step and runs the function if that many messages and questions fit in. Returns nil if they don't, or if
	// another pattern was selected.
	between { |t, count, action|
		var step = 15 / (seqtrak.get("/seqtrak/project/tempo") ? 120), end = Main.elapsedTime + (step * 2).max(1), before, result, last;
		// Measured: past 210 BPM a synth, and past 240 a drum, would skip a note of the pattern that plays.
		var needs = count * 0.00025 + if(t < 8) { 0.055 } { 0.056 };
		if(needs > step) { tooMany = true; ^nil };
		// At a slow tempo there is time for several of them in one step.
		last = (6 - (needs + 0.07 / step * 6).roundUp).clip(0, 5);
		before = seqtrak.ticks;
		while { seqtrak.ticks == before or: { seqtrak.ticks % 6 > last } } {
			if(Main.elapsedTime > end or: { isPlaying.value.not }) { ^nil };    // it was stopped
			0.001.wait
		};
		if(this.selected(t) != own[\slot]) { ^nil };
		started = Main.elapsedTime;
		result = action.value;
		slowest = max(slowest, Main.elapsedTime - started);
		^result
	}
	paste { |t, from, to|
		this.send(16r77, 1, 16r20, [t - 1, from]); this.pause(0.006);
		this.send(16r77, 1, 16r21, [t - 1, to]); this.pause(0.006)
	}
	// All at once, and then until the SEQTRAK has worked through it. The length comes last: right after it has changed, a
	// synth that plays refuses notes behind the old end.
	burst { |t, slot, item|
		this.erase(t, slot);
		this.messages(t, item[\events]).do { |m| this.send(*m) };
		this.setLength(t, slot, item[\length]);
		this.askOnce([this.lengthAddress(t, slot)], 0.05)
	}

	// A part of the questions between two steps, the rest between the next ones.
	readThrough { |t, slot, addresses|
		var got = IdentityDictionary.new, tries = 0;
		while { got.size < addresses.size } {
			var part = addresses.select { |a| got[a].isNil }.keep(portion);
			if(tries > (addresses.size / portion + 4)) { ^nil };
			tries = tries + 1;
			this.between(t, this.messages(t, own[\events]).size + part.size, {
				this.paste(t, slot, own[\slot]);
				this.exchange(part, 0.035);
				part.do { |a| answers[a] !? { |d| got[a] = d } };
				this.burst(t, own[\slot], own)
			}) ?? { ^nil }
		};
		^addresses.collect { |a| got[a] }
	}
	putThrough { |t, slot, item|
		3.do {
			this.between(t, this.messages(t, own[\events] ++ item[\events]).size, {
				this.burst(t, own[\slot], item);
				this.paste(t, own[\slot], slot);
				this.burst(t, own[\slot], own)
			});
			if(tooMany) { ^false };
			if(this.isThere(t, slot, item)) { ^true }
		};
		^false
	}
	isOwnBack { |t|
		var item = own;
		if(item.isNil) { ^true };
		own = nil;    // from here on directly
		3.do {
			if(this.isThere(t, item[\slot], item)) { ^true };
			if(this.selected(t) != item[\slot]) { own = item; this.setLost(t, [item] ++ this.lost(t)); ^false };
			this.burst(t, item[\slot], item)
		};
		this.setLost(t, [item] ++ this.lost(t));
		^false
	}

	// nil if a single answer is missing.
	read { |t, slot|
		var length = this.ask([this.lengthAddress(t, slot)]), events, locks = false, many = if(own.isNil) { 16 } { 48 };
		// The playing pattern itself is read directly.
		var ask = { |list| if(own.isNil or: { list.isEmpty }) { this.ask(list) } { this.readThrough(t, slot, list) } };
		if(length.isNil) { ^nil };
		length = length[0][0] << 7 | length[0][1];
		if(t < 8) {
			var at = { |kind, step| 16r70 << 16 | (kind + t - 1 << 8) | step }, steps = (0 .. length - 1);
			var notes = ask.(steps.collect { |s| at.(16r40, s) }), extra;
			if(notes.isNil) { ^nil };
			extra = ask.(steps.collect { |s| at.(16r50, s) });
			if(extra.isNil) { ^nil };
			locks = extra.any(_.notEmpty);
			steps = steps.select { |s| notes[s].notEmpty };
			extra = ask.(steps.collect { |s| at.(16r60, s) });
			if(extra.isNil) { ^nil };
			events = steps.collect { |s, i| [s] ++ notes[s] ++ [extra[i][0] ? 0] }
		} {
			var end = false, part;
			events = [];
			while { end.not } {
				part = ask.((0..many - 1).collect { |i| i = i + events.size; 16r75 << 16 | ((t - 8 << 4) + (i >> 7) << 8) | (i & 127) });
				if(part.isNil) { ^nil };
				end = part.any(_.isEmpty);
				events = events ++ part.reject(_.isEmpty)
			}
		};
		^(slot: slot, length: length, events: events, locks: locks)
	}

	lengthAddress { |t, slot| ^16r30 << 16 | (16r50 + t - 1 << 8) | (16r16 + (slot * 2)) }

	// As fast as the answers come. nil if one is missing.
	askOnce { |addresses, limit|
		this.exchange(addresses, limit);
		^if(addresses.any { |a| answers[a].isNil }) { nil } { addresses.collect { |a| answers[a] } }
	}
	exchange { |addresses, limit, more = false|
		var end = Main.elapsedTime + limit, sent = 0, had;
		if(more.not) { answers = IdentityDictionary.new };
		had = answers.size;
		wanted = IdentitySet.newFrom(addresses);
		while { (answers.size - had) < addresses.size and: { Main.elapsedTime < end } } {
			while { sent < addresses.size and: { sent - (answers.size - had) < open } } {
				seqtrak.sendRaw(16r30, addresses[sent], []); sent = sent + 1
			};
			0.001.wait
		}
	}

	// Single answers get lost now and then, so ask again.
	ask { |addresses|
		answers = IdentityDictionary.new;
		4.do {
			var missing = addresses.select { |a| answers[a].isNil };
			if(missing.notEmpty) { this.exchange(missing, timeout + (missing.size * gap), true) }
		};
		^if(addresses.any { |a| answers[a].isNil }) { nil } { addresses.collect { |a| answers[a] } }
	}
}
