// Eight sections of eight moments. A moment is a photo of the arrangement: pattern, mute, volume, pan, reverb and delay
// of every track, and the recorded movements. The music stays on the SEQTRAK. Each section has one selected moment, which it plays when launched.
Sections {
	classvar <rates, <rateNames, <paths;
	var <seqtrak, <mover, <isPlaying, folder, layers, <params;
	var <moments, <moves, <>movements;    // moves: the movements of each moment, by setting. movements: those that play now
	var <selected, <current, <waiting, <>quantum = 96, <>glides = false, <>length = 96, <excluded;
	var now = 0, photo, ending, loaded, watcher, <undo;
	var <>onLand, <>onChange;    // called when a launch lands, and when there is something new to show

	*initClass {
		rates = [768, 384, 192, 96, 24, 12, 6, 3];    // ticks, as printed on the APC64's track buttons
		rateNames = ["8 bars", "4 bars", "2 bars", "1 bar", "1/4", "1/8", "1/16", "1/32"];
		paths = ["pattern_select", "mute", "volume", "pan", "sound/reverb_send", "sound/variation_send"]
	}

	// folder: where the moments are kept, one file per SEQTRAK project. nil: nowhere.
	*new { |seqtrak, mover, isPlaying, folder| ^super.newCopyArgs(seqtrak, mover, isPlaying, folder).init }

	init {
		layers = mover.layers;
		params = paths.collect { |path| (1..11).collect { |t| seqtrak.table.at("/seqtrak/track/" ++ t ++ "/" ++ path) } }.flat;
		excluded = Set.new; ending = Set.new;
		this.clear;
		watcher = { |p| params.includes(p) or: { p === this.nameParam } or: { moves.any { |list| list.any { |m| m.notNil and: { m.keys.any { |q| q === p or: { q.typeParam === p } } } } } } };
		seqtrak.watchers.add(watcher);
		seqtrak.addDependant(this);
		seqtrak.read(params ++ [this.projectParam, this.nameParam])
	}
	free { seqtrak.watchers.remove(watcher); seqtrak.removeDependant(this) }

	clear { moments = { nil ! 8 } ! 8; moves = { nil ! 8 } ! 8; selected = 0 ! 8; current = nil; waiting = nil; photo = nil; undo = nil; ending.clear }

	nameParam { ^seqtrak.table.at("/seqtrak/project/project_name") }
	projectParam { ^seqtrak.table.at("/seqtrak/live/project") }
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

	// Replaces what was there.
	storeAt { |section, i|
		var values = this.take;
		if(values.isNil) { ^nil };
		this.put(section, i, values, movements !? { movements.copyAll });
		if(this.plays(section)) { selected[section] = i; current = [section, i]; photo = values };
		this.save;
		onChange.value;
		^i
	}

	remove { |section, i|
		if(this.isFilled(section, i).not) { ^false };
		this.put(section, i, nil);
		this.save;
		onChange.value;
		^true
	}

	// Takes back the last store or removal. Again: brings it back.
	undoLast {
		var u = undo;
		if(u.isNil) { ^nil };
		this.put(u[0], u[1], u[2], u[3]);
		if(u[2].notNil and: { current == [u[0], u[1]] }) { photo = u[2] };
		this.save;
		onChange.value;
		^u
	}

	put { |section, i, values, moving|
		undo = [section, i, moments[section][i], moves[section][i]];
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
		case
		{ waiting.notNil and: { waiting[\section] == section } and: { waiting[\whole] } } { waiting[\moment] = moment }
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

	request { |section, glide, whole|
		waiting = (section: section, moment: selected[section], glide: glide, whole: whole);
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
		var restarted = count < now;
		now = count;
		if(waiting.notNil and: { restarted or: { isPlaying.value.not } or: { now >= (waiting[\at] - this.lead) } }) { this.land }
	}

	land {
		var w = waiting, next = moments[w[\section]][w[\moment]];
		waiting = nil;
		onLand.value(w);
		this.apply(next, w[\whole] or: { photo.isNil }, if(w[\glide]) { length } { 0 },
			this.swapMovements(moves[w[\section]][w[\moment]] ? IdentityDictionary.new, w[\glide]));
		current = [w[\section], w[\moment]]; photo = next;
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

	// --- one file per project: section, moment, then the values. For a movement: section, moment, "move", setting, its loop ---

	file {
		var number = seqtrak.get(this.projectParam), name = seqtrak.get(this.nameParam);
		if(folder.isNil or: { number.isNil } or: { name.isNil }) { ^nil };
		^folder +/+ (number + 1).asString ++ " " ++ name.select { |c| c.ascii.inclusivelyBetween(32, 126) and: { c.isAlphaNum or: { " -_".includes(c) } } } ++ ".tsv"
	}

	save {
		var path = this.file, text = "";
		if(path.isNil) { ^this };
		moments.do { |list, s| list.do { |m, i| m !? {
			text = text ++ ([s + 1, i + 1] ++ m).join("\t") ++ "\n";
			moves[s][i] !? { |all| all.keysValuesDo { |p, loop| text = text ++ [s + 1, i + 1, "move", p.path, loop.join(" ")].join("\t") ++ "\n" } }
		} } };
		try {
			File.mkdir(folder);
			if(File.exists(path)) { File.delete(path ++ ".old"); File.copy(path, path ++ ".old") };
			File.use(path, "w") { |f| f.write(text) }
		} { |e| "Sections: can't write %".format(path).warn; e.errorString.postln }
	}

	load {
		var path = this.file;
		if(path == loaded) { ^this };
		loaded = path;
		this.clear;
		if(path.notNil and: { File.exists(path) }) {
			File.readAllString(path).split($\n).do { |line|
				var parts = line.split($\t), v = parts.collect(_.asInteger);
				if(parts[2] == "move" and: { parts.size == 5 } and: { v[0].inclusivelyBetween(1, 8) } and: { v[1].inclusivelyBetween(1, 8) }) {
					var p = seqtrak.table.at(parts[3]), loop = parts[4].split($ ).collect(_.asInteger);
					if(p.notNil and: { Movements.lengths.includes(loop.size) }) {
						if(moves[v[0] - 1][v[1] - 1].isNil) { moves[v[0] - 1][v[1] - 1] = IdentityDictionary.new };
						moves[v[0] - 1][v[1] - 1][p] = loop
					}
				};
				if(v.size == (params.size + 2) and: { v[0].inclusivelyBetween(1, 8) } and: { v[1].inclusivelyBetween(1, 8) }) {
					moments[v[0] - 1][v[1] - 1] = v.drop(2)
				}
			};
			8.do { |s| selected[s] = moments[s].detectIndex(_.notNil) ? 0 };
			// Known beforehand, so that they play as soon as their moment is launched
			movements !? { movements.ask(moves.flat.reject(_.isNil).collect { |m| m.keys.asArray }.flat) }
		};
		onChange.value
	}

	update { |object, what, p, raw|
		if(what != \value) { ^this };
		// Another project: its name comes next, and only then its moments.
		if(p === this.projectParam) { seqtrak.forget([this.nameParam]); seqtrak.read([this.nameParam]); if(loaded.notNil) { loaded = nil; this.clear; onChange.value } };
		if(p === this.nameParam) { this.load }
	}
}
