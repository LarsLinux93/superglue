// Eight sections of eight moments. A moment is a photo of the arrangement: pattern, mute, volume, pan, reverb and delay
// of every track, and the recorded movements. The music stays on the SEQTRAK. A section plays its selected moment, or a loop of several.
// Several sections can play in sequence, each as often as its number of repeats. The scenes of the SEQTRAK can be moments too.
Sections {
	classvar <rates, <rateNames, <paths;
	var <seqtrak, <mover, <isPlaying, layers, <params;
	var <moments, <moves, <>movements;    // moves: the movements of each moment, by setting. movements: those that play now
	var <selected, <current, <>quantum = 96, <>glides = false, <>length = 96, <excluded;
	var <lengths, patternSteps;    // lengths: of each moment in steps, nil: as long as its longest pattern
	var <loops, <repeats, <sequence, <pass = 0;    // loops: first and last moment of each section, or nil. sequence: first and last section, or nil
	var <queued, <step;    // the launch that waits, and the next change of a loop or sequence. A loop goes on while a launch waits
	var since, ends, fresh = false;    // since: when the moment that plays began. ends: when its length is over
	var gliding, carried, taken;    // gliding: where the glide goes. carried: settings with a movement. taken: those someone took over
	var scenes, importing, listener;
	var now = 0, photo, loaded, watcher, watched, <undo;
	var <>isBlocked;    // a function: true while no pattern may change. What lands then does so right afterwards, and the beat stays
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
		excluded = Set.new; carried = List.new; taken = IdentitySet.new;
		this.clear;
		watcher = { |p| this.watched.includes(p) };    // called for every setting of a project, so it has to be fast
		seqtrak.watchers.add(watcher);
		seqtrak.addDependant(this);
		listener = { |address, data| if(scenes.notNil and: { address >> 8 == 16r7140 } and: { address & 127 < 16 }) { scenes[address & 127] = data } };
		seqtrak.onAnswer = seqtrak.onAnswer.addFunc(listener);
		seqtrak.read(params ++ patternSteps.flat ++ [this.projectParam])
	}
	free { importing !? { importing.stop }; seqtrak.onAnswer = seqtrak.onAnswer.removeFunc(listener); seqtrak.watchers.remove(watcher); seqtrak.removeDependant(this) }

	clear {
		// It belongs to another project from now on, so nothing goes back there.
		params.drop(22).do { |p| mover.cancel(p) };
		carried.do { |p| mover.cancel(p, \glide); layers.drop(p) };
		carried = List.new; this.letGo;
		moments = { nil ! 8 } ! 8; moves = { nil ! 8 } ! 8; lengths = { nil ! 8 } ! 8; loops = nil ! 8; repeats = 1 ! 8; selected = 0 ! 8;
		sequence = nil; current = nil; queued = nil; step = nil; photo = nil; undo = nil; watched = nil
	}

	// Everything a moment holds, with the settings its movements belong to
	watched {
		^watched ?? {
			watched = IdentitySet.new; watched.addAll(params); watched.addAll(patternSteps.flat);
			moves.flat.do { |m| m !? { m.keysDo { |p| watched.add(p); p.typeParam !? { |type| watched.add(type) } } } };
			watched
		}
	}

	projectParam { ^seqtrak.table.at("/seqtrak/live/project") }
	isEmpty { ^moments.flat.every(_.isNil) }
	// What plays now is no moment any more. The next one is restored completely.
	leave { this.unglide; sequence = nil; queued = nil; step = nil; current = nil; since = nil; ends = nil; photo = nil; onChange.value }
	isFilled { |section, moment| ^moments[section][moment].notNil }
	isEmptySection { |section| ^moments[section].every(_.isNil) }

	// --- storing ---

	// The normal values, without a glide that has begun. nil if the SEQTRAK hasn't told all of them yet.
	take {
		var values = params.collect { |p| mover.target(p) ? layers.normal(p) };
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
		moves[section][i] = moving; watched = nil;
		step = nil;    // it could be another one now
		if(values.isNil and: { queued.notNil } and: { queued[\section] == section } and: { queued[\moment] == i }) { queued = nil };
		// The selected moment always exists, unless the section is empty.
		if(this.isFilled(section, selected[section]).not) { selected[section] = moments[section].detectIndex(_.notNil) ? 0 }
	}
	plays { |section| ^current.notNil and: { current[0] == section } }

	// --- launching ---

	waiting { ^queued ? step }
	remaining { ^this.waiting !? { |w| w[\at] - now } }

	// Choosing in the section that plays also goes there, but only changes what differs between the two moments. The loop of the section is gone.
	select { |section, moment|
		if(this.isFilled(section, moment).not) { ^false };
		loops[section] = nil; selected[section] = moment;
		this.go(section, moment);
		^true
	}
	// What a section begins with has changed.
	go { |section, moment|
		step = nil;
		if(queued.notNil and: { queued[\section] == section }) { if(queued[\whole]) { queued[\moment] = moment; ^onChange.value } { queued = nil } };
		if(this.plays(section) and: { this.partsOf(section).includes(current[1]).not }) { ^this.request(section, false, moment, sequence) };
		onChange.value
	}

	// The next filled one to the left or right
	stepBy { |section, by|
		var i = selected[section] + by;
		while { i.inclusivelyBetween(0, 7) and: { this.isFilled(section, i).not } } { i = i + by };
		^i.inclusivelyBetween(0, 7) and: { this.select(section, i) }
	}

	// Restores the whole photo. Again while it waits: cancel. atEnd: when the section that plays has come to its end.
	launch { |section, atEnd = false|
		if(this.isEmptySection(section)) { ^\empty };
		if(queued.notNil and: { queued[\section] == section } and: { queued[\whole] } and: { queued[\sequence].isNil } and: { queued[\asked] == atEnd }) {
			this.cancel; ^\cancelled
		};
		this.request(section, true, this.startOf(section), nil, atEnd);
		^\launched
	}
	cancel { if(this.waiting.notNil) { queued = nil; step = nil; onChange.value } }

	// Plays all sections between two, each with its loop and as often as its repeats, and begins again.
	// Returns how many there are. With less than two there is no sequence.
	playBetween { |a, b, atEnd = false|
		var range = [a, b].sort, filled = this.sectionsIn(range);
		if(filled.size > 1) { this.request(filled[0], true, this.startOf(filled[0]), range, atEnd) };
		^filled.size
	}
	sectionsIn { |range| ^(range[0] .. range[1]).reject { |s| this.isEmptySection(s) } }
	inSequence { |section| var range = if(queued.notNil and: { queued[\whole] }) { queued[\sequence] } { sequence }; ^range.notNil and: { section.inclusivelyBetween(range[0], range[1]) } }

	request { |section, whole, moment, range, atEnd = false|
		queued = (section: section, moment: moment, whole: whole, sequence: range, end: atEnd, asked: atEnd);
		step = nil;
		if(isPlaying.value.not and: { isBlocked.value != true }) { ^this.land(queued) };
		queued[\at] = if(atEnd and: { this.runs }) { this.passEnd } {
			var q = quantum.max(6);    // the SEQTRAK changes patterns on a step at the earliest
			queued[\end] = false;
			(now + this.lead div: q) + 1 * q
		};
		onChange.value
	}

	// --- loops: every section can have one ---

	// All moments between two, in order. Returns how many there are. With less than two there is nothing to loop.
	setLoop { |section, a, b|
		var range = [a, b].sort, filled = this.filledIn(section, range);
		if(filled.size > 1) { loops[section] = range; selected[section] = filled[0]; this.go(section, filled[0]) };
		^filled.size
	}
	setRepeats { |section, n| repeats[section] = n.clip(1, 64); step = nil; onChange.value }
	filledIn { |section, range| ^(range[0] .. range[1]).select { |i| this.isFilled(section, i) } }
	hasLoop { |section| ^loops[section].notNil and: { this.filledIn(section, loops[section]).notEmpty } }
	// The moments a section plays. Those that are stored inside its loop meanwhile join it.
	partsOf { |section| ^if(this.hasLoop(section)) { this.filledIn(section, loops[section]) } { [selected[section]] } }
	startOf { |section| ^this.partsOf(section)[0] }
	isChosen { |section, i| ^if(this.hasLoop(section)) { i.inclusivelyBetween(*loops[section]) } { selected[section] == i } }
	stepsOfSection { |section| ^this.partsOf(section).collect { |i| this.stepsOf(section, i) }.sum }

	// What follows the moment that plays: [section, moment], or nil if it just goes on.
	follower {
		var s = current[0], parts = this.partsNow, later = parts.detect(_ > current[1]), list, next;
		if(queued.notNil and: { queued[\section] == s } and: { queued[\whole].not }) { ^nil };    // on its way to another moment
		if(later.notNil) { ^[s, later] };
		if(sequence.notNil and: { this.inside(s) } and: { pass + 1 >= repeats[s] }) {
			list = this.sectionsIn(sequence);
			next = list.detect(_ > s) ? list[0];
			if(next.notNil and: { next != s }) { ^[next, this.startOf(next)] }
		};
		^if(parts[0] == current[1]) { nil } { [s, parts[0]] }
	}
	partsNow { ^if(this.hasLoop(current[0])) { this.partsOf(current[0]) } { [current[1]] } }
	inside { |section| ^section.inclusivelyBetween(sequence[0], sequence[1]) }

	runs { ^current.notNil and: { since.notNil } }
	// Whole lengths since the moment began, so changing its length meanwhile keeps the beat.
	changeAt {
		var length = this.stepsOf(*current).max(4) * 6;
		^since + ((now + this.lead - since) div: length + 1 * length)
	}
	// When the section has played its loop once more
	passEnd { ^this.changeAt + (this.partsNow.select(_ > current[1]).collect { |i| this.stepsOf(current[0], i).max(4) * 6 }.sum) }

	// What changes next, by hand or by itself: section, moment, time, whether it restores everything, whether it was launched. Or nil.
	upcoming {
		var next = if(this.runs) { this.follower }, at = if(next.notNil) { this.changeAt };
		^case
		{ step.notNil and: { step[\at] - now <= this.lead } and: { queued.isNil } } { [step[\section], step[\moment], step[\at], false, false] }    // late
		{ next.notNil and: { queued.isNil or: { at < queued[\at] } } } { [next[0], next[1], at, false, false] }
		{ queued.notNil } { [queued[\section], queued[\moment], queued[\at], queued[\whole], true] }
	}
	// Ticks to it, for what grows towards it.
	untilNext { ^this.upcoming !? { |u| u[2] - now } }
	// Too near to begin something that takes a while: two bars, but short moments of a loop leave half of their time.
	isNear { var u = this.upcoming; ^u.notNil and: { u[2] - now <= if(u[4]) { 192 } { (this.stepsOf(*current).max(4) * 3).min(192) } } }

	// --- lengths, in steps ---

	stepsOf { |section, i| ^lengths[section][i] ?? { this.longest(moments[section][i]) } }
	// The longest pattern that can be heard, or of all if everything is muted.
	longest { |values|
		var heard = (0..10).select { |t| values.notNil and: { values[11 + t] == 0 } };
		if(values.isNil) { ^128 };
		if(heard.isEmpty) { heard = (0..10) };
		^heard.collect { |t| patternSteps[t][values[t]] !? { |p| seqtrak.get(p) } ? 0 }.maxItem.max(0).asInteger !? { |n| if(n > 0) { n } { 128 } }
	}
	setLength { |section, i, steps| if(this.isFilled(section, i)) { lengths[section][i] = steps; step = nil } }

	// The SEQTRAK decides on the next pattern shortly before its first note, so everything is sent about 40 ms earlier.
	lead {
		var tempo = seqtrak.get("/seqtrak/project/tempo") ? 120;
		^(0.04 * tempo * 24 / 60).roundUp.asInteger.clip(1, 5)
	}
	tick { |count|
		var restarted = count < now, playing = isPlaying.value, lead = this.lead, blocked = isBlocked.value == true, next;
		now = count;
		if(restarted) { fresh = true };
		// The one that plays starts again with the SEQTRAK. That it plays can be known a little later than its first tick.
		if(step.notNil and: { restarted or: { playing.not } }) { step = nil; onChange.value };
		if(playing) {
			if(restarted) { since = 0; ends = nil };
			if(since.isNil and: { current.notNil }) { since = if(fresh) { 0 } { now } }
		} { since = nil; ends = nil; if(restarted.not and: { now > 48 }) { fresh = false } };
		case
		{ queued.notNil and: { restarted or: { playing.not } or: { now + lead >= queued[\at] } } } {
			if(blocked) { queued[\end] = false; if(restarted) { queued[\at] = 0 } } { this.land(queued) }
		}
		{ step.notNil and: { now + lead >= step[\at] } } { if(blocked.not) { this.land(step) } }
		{ ends.notNil and: { now + lead >= ends } } {
			next = this.follower;
			if(next.notNil) {
				step = (section: next[0], moment: next[1], whole: false, step: true, at: ends);
				if(blocked.not) { this.land(step) }
			} { since = ends; pass = pass + 1 }
		};
		if(playing and: { this.runs }) {
			ends = this.changeAt;
			if(queued.notNil and: { queued[\end] }) { queued[\at] = this.passEnd }
		};
		next = if(playing) { this.upcoming };
		// It is announced one bar before.
		if(next.notNil and: { next[4].not } and: { step.isNil } and: { next[2] - now <= 96 }) {
			step = (section: next[0], moment: next[1], whole: false, step: true, at: next[2]);
			onChange.value
		};
		this.steer(next)
	}

	land { |w|
		var next = moments[w[\section]][w[\moment]], same = this.plays(w[\section]);
		if(w[\step] != true) { queued = nil; sequence = w[\sequence]; pass = 0 } {
			pass = if(same) { if(w[\moment] <= current[1]) { pass + 1 } { pass } } { 0 }
		};
		step = nil;
		onLand.value(w);
		movements !? { movements.replace(moves[w[\section]][w[\moment]] ? IdentityDictionary.new) };
		this.apply(next, w[\whole] or: { photo.isNil });
		current = [w[\section], w[\moment]]; photo = next;
		if(this.hasLoop(w[\section]).not) { selected[w[\section]] = w[\moment] };
		since = if(isPlaying.value and: { w[\at].notNil }) { if(w[\at] - now > this.lead) { now } { w[\at] } };
		ends = nil;
		onChange.value(w)
	}

	// A glide has arrived by now, except for what someone took over.
	apply { |next, whole|
		params.do { |p, i|
			var value = next[i], old = mover.target(p);
			if(whole.not and: { photo[i] == value }) { value = old };    // live changes stay
			if(value.notNil and: { taken.includes(p).not }) { mover.cancel(p); layers.set(p, value) }
		};
		this.letGo
	}

	// --- glides: the levels move before the change, and arrive together with it ---

	steer { |next|
		var place = if(glides and: { next.notNil } and: { next[2] - this.lead - now <= length }) { next };
		if(place != gliding) {
			this.unglide;
			if(place.notNil) { this.glide(*place); gliding = place }
		}
	}
	glide { |section, moment, at, whole|
		var goal = moments[section][moment], new = moves[section][moment], ticks = (at - this.lead - now - 2).max(1);
		whole = whole or: { photo.isNil };
		params.do { |p, i|
			var t = i % 11, normal, to, silent = params[11 + t];
			var changes = { |i| whole or: { photo[i] != goal[i] } };
			if(i >= 22 and: { excluded.includes(t + 1).not } and: { layers.normal(silent) == 0 }) {    // of a silent track nothing would be heard
				normal = mover.target(p) ? layers.normal(p);
				to = if(changes.(i)) { goal[i] } { normal };
				// A track that ends fades out, and gets its volume back once it is muted.
				if(i < 33 and: { goal[11 + t] > 0 } and: { changes.(11 + t) }) { to = 0 };
				if(movements !? { movements.has(p) } ? false) {
					// From where the movement is. It plays on below, in case the launch is cancelled.
					if(new.isNil or: { new[p].isNil } or: { to == 0 }) { carried.add(p); mover.add(p, \glide, to, ticks) }
				} { if(normal.notNil and: { to != layers.normal(p) or: { mover.target(p).notNil } }) { mover.add(p, nil, to, ticks, normal) } }
			}
		}
	}
	// Cancelled, or another change comes first: the levels go back within a bar.
	unglide {
		if(gliding.isNil) { ^this };
		params.do { |p, i| if(i >= 22) { mover.home(p) !? { |raw| mover.add(p, nil, raw, 96) } } };
		this.letGo
	}
	letGo {
		carried.do { |p| mover.cancel(p, \glide); layers.release(p, \glide) };
		carried = List.new; taken.clear; gliding = nil
	}

	// A finger or a knob takes over.
	grab { |p|
		if(mover.home(p).notNil or: { carried.includes(p) }) { taken.add(p) };
		if(carried.includes(p)) { carried = carried.reject { |x| x === p }; mover.cancel(p, \glide); layers.release(p, \glide) };
		mover.cancel(p)
	}

	// The SEQTRAK decides: with another project, all sections and moments are gone.
	open { |number|
		if(number == loaded) { ^this };
		if(loaded.notNil) { this.clear };
		loaded = number;
		onChange.value
	}

	// --- the scenes of the SEQTRAK: two for each section, as its loop ---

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
				8.do { |s| selected[s] = moments[s].detectIndex(_.notNil) ? 0; this.setLoop(s, 0, 1) };
				onChange.value
			};
			scenes = nil; importing = nil;
			done.value(count)
		}.play(SystemClock)
	}

	update { |object, what, p, raw| if(what == \value and: { p === this.projectParam }) { this.open(raw) } }
}
