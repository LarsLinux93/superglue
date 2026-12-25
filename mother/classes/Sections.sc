// Eight sections of eight moments. A moment is a photo of the arrangement: pattern, mute, volume, pan, reverb and delay
// of every track, and the recorded movements. The music stays on the SEQTRAK. Each section has one selected moment, which it plays when launched.
// A loop plays all moments from one to another, each for its length. The scenes of the SEQTRAK can be moments too.
Sections {
	classvar <rates, <rateNames, <paths;
	var <seqtrak, <mover, <isPlaying, layers, <params;
	var <moments, <moves, <>movements;    // moves: the movements of each moment, by setting. movements: those that play now
	var <selected, <current, <waiting, <>quantum = 96, <>glides = false, <>length = 96, <excluded;
	var <lengths, patternSteps;    // lengths: of each moment in steps, nil: as long as its longest pattern
	var <loop, since, fresh = false;    // loop: its first and last moment, counted from 0 to 63. since: when the moment that plays began
	var scenes, importing, listener;
	var now = 0, photo, ending, loaded, books, watcher, <undo;
	var <>onLand, <>onChange;    // called when a launch lands, and when there is something new to show

	*initClass {
		rates = [768, 384, 192, 96, 24, 12, 6, 3];    // ticks, as printed on the APC64's track buttons
		rateNames = ["8 bars", "4 bars", "2 bars", "1 bar", "1/4", "1/8", "1/16", "1/32"];
		paths = ["pattern_select", "mute", "volume", "pan", "sound/reverb_send", "sound/variation_send"]
	}

	*new { |seqtrak, mover, isPlaying| ^super.newCopyArgs(seqtrak, mover, isPlaying).init }

	init {
		layers = mover.layers;
		params = paths.collect { |path| (1..11).collect { |t| seqtrak.table.at("/seqtrak/track/" ++ t ++ "/" ++ path) } }.flat;
		patternSteps = (1..11).collect { |t| (1..6).collect { |i| seqtrak.table.at("/seqtrak/track/" ++ t ++ "/pattern_" ++ i ++ "_step") } };
		books = IdentityDictionary.new; excluded = Set.new; ending = Set.new;
		this.clear;
		watcher = { |p| params.includes(p) or: { patternSteps.any(_.includes(p)) } or: { moves.any { |list| list.any { |m| m.notNil and: { m.keys.any { |q| q === p or: { q.typeParam === p } } } } } } };
		seqtrak.watchers.add(watcher);
		seqtrak.addDependant(this);
		listener = { |address, data| if(scenes.notNil and: { address >> 8 == 16r7140 } and: { address & 127 < 16 }) { scenes[address & 127] = data } };
		seqtrak.onAnswer = seqtrak.onAnswer.addFunc(listener);
		seqtrak.read(params ++ patternSteps.flat ++ [this.projectParam])
	}
	free { importing !? { importing.stop }; seqtrak.onAnswer = seqtrak.onAnswer.removeFunc(listener); seqtrak.watchers.remove(watcher); seqtrak.removeDependant(this) }

	clear { moments = { nil ! 8 } ! 8; moves = { nil ! 8 } ! 8; lengths = { nil ! 8 } ! 8; loop = nil; selected = 0 ! 8; current = nil; waiting = nil; photo = nil; undo = nil; ending.clear }

	projectParam { ^seqtrak.table.at("/seqtrak/live/project") }
	isEmpty { ^moments.flat.every(_.isNil) }
	// What plays now is no moment any more. The next one is restored completely.
	leave { ending.clear; loop = nil; waiting = nil; current = nil; photo = nil; onChange.value }
	isFilled { |section, moment| ^moments[section][moment].notNil }
	isEmptySection { |section| ^moments[section].every(_.isNil) }

	// --- storing ---

	// The normal values, as they will be when running glides have ended. nil if the SEQTRAK hasn't told all of them yet.
	take {
		var values = params.collect { |p, i|
			var t = i % 11 + 1;
			if(ending.includes(t) and: { i < 33 and: { i >= 11 } }) { photo[i] } { mover.target(p) ? layers.normal(p) }
		};
		^if(values.includes(nil)) { nil } { values }
	}

	// Only ever fills an empty moment. Returns its number, \full, or nil if there was nothing to store yet.
	store { |section|
		var i = moments[section].indexOf(nil);
		^if(i.isNil) { \full } { this.storeAt(section, i) }
	}

	// Replaces what was there, but the length stays.
	storeAt { |section, i|
		var values = this.take;
		if(values.isNil) { ^nil };
		this.put(section, i, values, movements !? { movements.copyAll }, lengths[section][i]);
		if(this.plays(section)) { selected[section] = i; current = [section, i]; photo = values };
		onChange.value;
		^i
	}

	remove { |section, i|
		if(this.isFilled(section, i).not) { ^false };
		this.put(section, i, nil);
		onChange.value;
		^true
	}

	// Takes back the last store or removal. Again: brings it back.
	undoLast {
		var u = undo;
		if(u.isNil) { ^nil };
		this.put(u[0], u[1], u[2], u[3], u[4]);
		if(u[2].notNil and: { current == [u[0], u[1]] }) { photo = u[2] };
		onChange.value;
		^u
	}

	put { |section, i, values, moving, length|
		undo = [section, i, moments[section][i], moves[section][i], lengths[section][i]];
		lengths[section][i] = length;
		moments[section][i] = values;
		moves[section][i] = moving;
		if(values.isNil and: { waiting.notNil } and: { waiting[\section] == section } and: { waiting[\moment] == i }) { waiting = nil };
		// The selected moment always exists, unless the section is empty.
		if(this.isFilled(section, selected[section]).not) { selected[section] = moments[section].detectIndex(_.notNil) ? 0 }
	}
	plays { |section| ^current.notNil and: { current[0] == section } }

	// --- launching ---

	// Choosing in the section that plays also goes there, but only changes what differs between the two moments.
	select { |section, moment|
		if(this.isFilled(section, moment).not) { ^false };
		selected[section] = moment;
		if(current == [section, moment] and: { waiting.isNil or: { this.isStep } }) { loop = nil; if(this.isStep) { waiting = nil } };    // it stays
		case
		{ waiting.notNil and: { waiting[\section] == section } and: { waiting[\whole] } } { waiting[\moment] = moment; waiting[\loop] = nil }
		{ current.notNil and: { current[0] == section } } {
			if(current[1] != moment) { this.request(section, glides, false) } {
				if(waiting.notNil and: { waiting[\section] == section }) { waiting = nil }    // back to the one that plays
			}
		};
		onChange.value;
		^true
	}

	// The next filled one to the left or right
	step { |section, by|
		var i = selected[section] + by;
		while { i.inclusivelyBetween(0, 7) and: { this.isFilled(section, i).not } } { i = i + by };
		^i.inclusivelyBetween(0, 7) and: { this.select(section, i) }
	}

	// Restores the whole photo. Again while it waits: cancel.
	launch { |section, glide|
		if(this.isFilled(section, selected[section]).not) { ^\empty };
		if(waiting.notNil and: { waiting[\section] == section } and: { waiting[\moment] == selected[section] } and: { waiting[\whole] }) {
			waiting = nil; onChange.value; ^\cancelled
		};
		this.request(section, glide ? glides, true);
		^\launched
	}

	cancel { if(waiting.notNil) { waiting = nil; onChange.value } }

	// The SEQTRAK plays one moment after the other, from the upper left to the lower right. first and last: [section, moment].
	// Returns how many there are. With less than two there is nothing to loop.
	loopBetween { |first, last|
		var range = [first, last].collect { |m| m[0] * 8 + m[1] }.sort, filled = this.filledIn(range), start;
		if(filled.size > 1) {
			start = [filled[0] div: 8, filled[0] % 8];
			this.request(start[0], glides, current != start, start[1], range)
		};
		^filled.size
	}
	filledIn { |range| ^(range[0] .. range[1]).select { |i| this.isFilled(i div: 8, i % 8) } }
	range { ^waiting !? { waiting[\loop] } ? loop }    // of the loop that plays or waits
	inLoop { |section, moment| var range = this.range; ^range.notNil and: { (section * 8 + moment).inclusivelyBetween(range[0], range[1]) } }
	isStep { ^waiting.notNil and: { waiting[\step] == true } }

	// The moment after the one that plays, or nil. Moments that are stored inside the loop meanwhile join it.
	nextInLoop {
		var filled = this.filledIn(loop), i = current[0] * 8 + current[1], next = filled.detect(_ > i) ? filled[0];
		^if(next.notNil and: { next != i }) { [next div: 8, next % 8] }
	}
	// Whole lengths since the moment began, so changing its length meanwhile keeps the beat.
	changeAt {
		var length = this.stepsOf(*current).max(4) * 6;
		^since + ((now + this.lead - since) div: length + 1 * length)
	}
	// Ticks to the next launch or change, for what grows towards it.
	untilNext { ^this.remaining ?? { if(loop.notNil and: { since.notNil } and: { this.nextInLoop.notNil }) { this.changeAt - now } } }

	// Its turn comes one bar before, so everything else can follow the countdown.
	follow {
		var at = this.changeAt, next;
		if(at - now > 96) { ^this };
		next = this.nextInLoop;
		if(next.notNil) {
			waiting = (section: next[0], moment: next[1], glide: glides, whole: false, step: true, at: at);
			onChange.value
		}
	}

	// --- lengths, in steps ---

	stepsOf { |section, i| ^lengths[section][i] ?? { this.longest(moments[section][i]) } }
	// The longest pattern that can be heard, or of all if everything is muted.
	longest { |values|
		var heard = (0..10).select { |t| values.notNil and: { values[11 + t] == 0 } };
		if(values.isNil) { ^128 };
		if(heard.isEmpty) { heard = (0..10) };
		^heard.collect { |t| patternSteps[t][values[t]] !? { |p| seqtrak.get(p) } ? 0 }.maxItem.max(0).asInteger !? { |n| if(n > 0) { n } { 128 } }
	}
	setLength { |section, i, steps| if(this.isFilled(section, i)) { lengths[section][i] = steps } }

	request { |section, glide, whole, moment, range|
		waiting = (section: section, moment: moment ? selected[section], glide: glide, whole: whole, loop: range);
		if(isPlaying.value) {
			var q = quantum.max(6);    // the SEQTRAK changes patterns on a step at the earliest
			waiting[\at] = (now + this.lead div: q) + 1 * q;
			onChange.value
		} { this.land }
	}

	// The SEQTRAK decides on the next pattern shortly before its first note, so everything is sent about 40 ms earlier.
	lead {
		var tempo = seqtrak.get("/seqtrak/project/tempo") ? 120;
		^(0.04 * tempo * 24 / 60).roundUp.asInteger.clip(1, 5)
	}
	remaining { ^waiting !? { waiting[\at] - now } }

	tick { |count|
		var restarted = count < now, playing = isPlaying.value;
		now = count;
		if(restarted) { fresh = true };
		// The one that plays starts again with the SEQTRAK. That it plays can be known a little later than its first tick.
		if(this.isStep and: { restarted or: { playing.not } }) { waiting = nil; onChange.value };
		if(loop.notNil) {
			if(playing) {
				if(restarted) { since = 0 };
				if(since.isNil) { since = if(fresh) { 0 } { now } };
				if(waiting.isNil) { this.follow }
			} { since = nil; if(restarted.not and: { now > 48 }) { fresh = false } }
		};
		if(waiting.notNil and: { restarted or: { playing.not } or: { now >= (waiting[\at] - this.lead) } }) { this.land }
	}

	land {
		var w = waiting, next = moments[w[\section]][w[\moment]];
		waiting = nil;
		onLand.value(w);
		this.apply(next, w[\whole] or: { photo.isNil }, if(w[\glide]) { length } { 0 },
			this.swapMovements(moves[w[\section]][w[\moment]] ? IdentityDictionary.new, w[\glide]));
		current = [w[\section], w[\moment]]; photo = next;
		selected[w[\section]] = w[\moment];
		if(w[\step] != true) { loop = w[\loop] };    // launched by hand: the loop ends or begins
		since = if(isPlaying.value and: { w[\at].notNil }) { if(w[\at] - now > this.lead) { now } { w[\at] } };
		onChange.value(w)
	}

	// Only the movements of the new moment play on. A glide begins where a movement was, and not at the value below it.
	// Returns the settings that this concerns.
	swapMovements { |new, glide|
		var from = IdentityDictionary.new;
		if(movements.isNil) { ^from };
		if(glide) {
			movements.copyAll.keys.do { |p|
				if(new[p].isNil and: { params.indexOf(p) !? { |i| i >= 22 and: { excluded.includes(i % 11 + 1).not } } ? false }) { from[p] = seqtrak.get(p) }
			}
		};
		from.keysValuesDo { |p, raw| layers.set(p, raw) };
		movements.replace(new);
		^from
	}

	apply { |next, whole, ticks, moved|
		var fades = { |t| ticks > 0 and: { excluded.includes(t).not } }, forced = ending.copy, fading = Set.new;
		ending.clear;
		params.do { |p, i|
			var t = i % 11 + 1, kind = i div: 11, value = next[i];
			if(whole or: { moved[p].notNil } or: { photo[i] != value } or: { mover.target(p).notNil } or: { kind.inclusivelyBetween(1, 2) and: { forced.includes(t) } }) {
				case
				{ kind == 0 } { layers.set(p, value) }
				// A track that ends fades out first, and gets its volume back once it is muted.
				{ kind == 1 } {
					var volume = params[22 + t - 1];
					if(value > 0 and: { layers.normal(p) == 0 } and: { fades.(t) }) {
						ending.add(t); fading.add(t);
						mover.add(volume, nil, 0, ticks, { ending.remove(t); layers.set(p, value); layers.set(volume, next[22 + t - 1]) })
					} { layers.set(p, value) }
				}
				{ kind == 2 and: { fading.includes(t) } } { }
				{ fades.(t) } { mover.add(p, nil, value, ticks) }
				{ mover.cancel(p); layers.set(p, value) }
			}
		}
	}

	// A finger or a knob takes over.
	grab { |p| mover.cancel(p) }

	// --- one set of moments per project, until superglue ends ---

	open { |number|
		if(number == loaded) { ^this };
		if(loaded.notNil) {
			books[loaded] = [moments, moves, lengths, selected];
			this.clear;
			books[number] !? { |book|
				#moments, moves, lengths, selected = book;
				// Known beforehand, so that they play as soon as their moment is launched
				movements !? { movements.ask(moves.flat.reject(_.isNil).collect { |m| m.keys.asArray }.flat) }
			}
		};
		loaded = number;
		onChange.value
	}

	// --- the scenes of the SEQTRAK: two for each section ---

	// Only for a project without moments. A scene has patterns, mutes and a length, the levels are those of now.
	// done is called with the number of scenes, or nil if the SEQTRAK didn't tell them all.
	importScenes { |done|
		if(importing.notNil or: { this.isEmpty.not }) { ^this };
		importing = Routine {
			var tries = 4, mix, count = 0, project = loaded;
			scenes = nil ! 16;
			while { tries > 0 and: { scenes.includes(nil) } } {
				16.do { |i| if(scenes[i].isNil) { seqtrak.sendRaw(16r30, 16r714000 | i, []); 0.02.wait } };
				0.3.wait;
				tries = tries - 1
			};
			mix = this.take;
			if(mix.isNil or: { scenes.includes(nil) } or: { this.isEmpty.not } or: { project != loaded }) { count = nil } {
				scenes.do { |data, n|
					if(data.size >= 25) {
						count = count + 1;
						moments[n div: 2][n % 2] = data.copyRange(2, 12).collect(_.clip(0, 5)) ++ data.copyRange(14, 24).collect { |m| if(m > 0) { 125 } { 0 } } ++ mix.drop(22);
						lengths[n div: 2][n % 2] = (data[0] << 7 | data[1]) !? { |steps| if(steps > 0) { steps } }
					}
				};
				8.do { |s| selected[s] = moments[s].detectIndex(_.notNil) ? 0 };
				onChange.value
			};
			scenes = nil; importing = nil;
			done.value(count)
		}.play(SystemClock)
	}

	update { |object, what, p, raw| if(what == \value and: { p === this.projectParam }) { this.open(raw) } }
}
