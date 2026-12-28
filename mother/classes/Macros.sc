// Eight strips on Device that fit the loaded sound, for sounds of our own on the two synth tracks, and their Boost.
//
// The sound is known by its name. Its two tags choose the strips: the type ("303") which ones, the character ("Rust") how
// far they go. One strip moves several settings, and several strips can move the same one: then their ways add up.
// All of it is added to what the sound has itself, see Layers, so changes made on the SEQTRAK stay underneath.
// The tables in data/ are made by tools/sounds.py.
Macros : SoundStrips {
	classvar <>folder, <rules, <sounds, factors = #[0.35, 0.6, 1, 1.3, 1.6];    // how far a strip goes, depth 1 to 5
	classvar stations = #["Short", "Fall", "own", "Hold", "Rise"];
	var spaced, strips, boosts, names, deciding, current, targets, <>onChange;    // onChange: a track has another sound, or its settings are called differently

	*initClass { folder = this.filenameSymbol.asString.dirname.dirname +/+ "data" }

	*load {
		var rows = { |name, f| File.use(folder +/+ name, "r") { |file|
			var line;
			while { (line = file.getLine(1024)).notNil } { if(line.notEmpty and: { line[0] != $# }) { f.(line.split($\t)) } }
		} };
		rules = (target: Dictionary.new, macro: Dictionary.new, slots: Dictionary.new, type: Dictionary.new, axis: Dictionary.new, character: Dictionary.new);
		rows.("tags.tsv", { |c|
			var kind = c[0].asSymbol;
			rules[kind][switch(kind, \type, { c[1] ++ this.key(c[2]) }, \character, { this.key(c[2]) }, { c[1] })] = c.drop(1)
		});
		sounds = Dictionary.new;
		rows.("sounds.tsv", { |c| c = c ++ ("" ! 7); sounds[c[0]] = c })
	}
	*key { |word| ^word.toLower.reject { |c| " -_".includes(c) } }

	// The SEQTRAK adds "_edit01" to the name when it stores a changed sound.
	*find { |name|
		var at;
		name = name.stripWhiteSpace;    // some names are filled up with spaces
		at = name.find("_edit");
		^sounds[name] ?? { at !? { sounds[name.keep(at)] } }
	}

	// Eight times [code, depth], or nil if no tag is one of ours. Their order doesn't matter.
	*layout { |category, tags|
		var type, character, slots, five, spare, depths, own, first, inserts = ["drv", "ens", "ins"], first4;
		tags = tags.collect { |t| this.key(t) };
		tags.do { |t| type = type ?? { rules[\type][category ++ t] }; character = character ?? { rules[\character][t] } };
		slots = rules[\slots][category];
		if(slots.isNil or: { type.isNil and: { character.isNil } }) { ^nil };
		first4 = slots[1].split($ );
		five = (type !? { type[2] } ?? { slots[2] }).split($ ); spare = type !? { type[3] } ?? { slots[3] };
		depths = character !? { character.copyRange(2, 7).collect(_.asInteger) } ?? { 3 ! 6 };
		own = character !? { rules[\axis][character[0]][1] } ? spare;
		first = depths[4] ! 3 ++ [depths[5]];
		case
		// The strip is there already: it gets the character's depth.
		{ five.includesEqual(own) } { first[five.indexOfEqual(own)] = depths[5]; first[3] = depths[4]; own = spare }
		// A sound has one insert effect, so only one strip for it.
		{ inserts.includesEqual(own) and: { five.any { |c| inserts.includesEqual(c) } } } { first[3] = depths[4]; own = spare };
		if(type.notNil and: { (type[4] ? "").notEmpty }) { first4[3] = type[4] };
		^[first4 ++ five ++ [own], depths.keep(4) ++ first].flop
	}

	// The tables are read at the start: it takes a sixth of a second, too long while something plays.
	*new { |seqtrak, layers, spaced| if(sounds.isNil) { this.load }; ^super.newCopyArgs(seqtrak, layers).init.setup(spaced) }
	tracks { ^#[8, 9] }

	setup { |argSpaced|
		spaced = argSpaced; current = IdentityDictionary.new; targets = IdentityDictionary.new;
		names = IdentityDictionary.new; deciding = IdentityDictionary.new; strips = IdentityDictionary.new; boosts = IdentityDictionary.new;
		this.tracks.do { |t|
			var later = { spaced.value(("/macros/" ++ t).asSymbol, 1, { this.apply(t) }) };    // both ends of a swipe arrive, whatever comes between
			names[t] = this.param(t, "sound/name");
			deciding[t] = ["sound/lfo/tempo_sync", "sound/insertion_a/type"].collect { |n| this.param(t, n) };
			strips[t] = (1..8).collect { |n| OwnParam("/macro/" ++ t ++ "/" ++ n, t, false, "%", later).addTo(seqtrak) };
			boosts[t] = OwnParam("/boost/" ++ t, t, false, "%", later).addTo(seqtrak)
		};
		seqtrak.read(names.values)
	}

	param { |t, path| ^seqtrak.table.at("/seqtrak/track/" ++ t ++ "/" ++ path) }

	// --- for the strips' pages ---

	// The title and eight strips for a track, or nil if its sound isn't one of ours
	page { |t| ^current[t] !? { |s| [s[\title]] ++ s[\strips].collect { |m, i| [m[\name], strips[t][i]] } } }
	boost { |t| ^current[t] !? { |s| s[\boost] !? { boosts[t] } } }
	stripsOf { |t| ^strips[t] ++ [boosts[t]] }

	// What has to be known: the name, then what decides which settings are moved, then these.
	paramsOf { |t| ^[names[t]] ++ if(current[t].isNil) { [] } { deciding[t] ++ this.targetsOf(t).keys.asArray } }
	watched { ^this.tracks.collect { |t| this.paramsOf(t) }.flat }

	// --- another sound ---

	let { |p| layers.forget(p, \macro) }

	arrived { |p|
		this.tracks.do { |t|
			if(resting.includes(t).not) {
				if(p === names[t]) { this.identify(t) };
				if(current[t].notNil and: { deciding[t].includes(p) }) { this.decide(t) }
			}
		};
		super.arrived(p)
	}

	identify { |t|
		var row = this.class.find(seqtrak.get(names[t]) ? ""), layout, elements;
		if(row === (current[t] !? { |s| s[\row] })) { ^this };
		this.leaveSound(t);
		layout = row !? { this.class.layout(row[1], row[2..3]) };
		if(layout.notNil) {
			elements = row[4].split($;);
			current[t] = (row: row, title: row[2..3].reject(_.isEmpty).join(" "),
				boost: if(row[6].notEmpty) { row[6].split($;).collect(_.asInteger) },
				strips: layout.collect { |c, i|
					var macro = rules[\macro][c[0]], moves = macro[2].split($ ).collect { |m| this.move(m, elements) };
					var middle = moves.any { |m| m[\both] };
					moves.do { |m| m[\points] = this.points(m[\ends], middle) };
					(name: macro[1], code: c[0], depth: c[1], home: if(middle) { 50 } { 0 }, safe: 100, moves: moves)
				});
			row[5].split($;).do { |s| if(s.notEmpty) { s = s.split($:).collect(_.asInteger); current[t][\strips][s[0] - 1][\safe] = s[1] } };
			current[t][\strips].do { |m, i|
				strips[t][i].setRest(if(m[\home] == 50) { 64 } { 0 });
				strips[t][i].value.centred_(m[\home] == 50).asText_({ |x| this.text(m, x) })
			}
		};
		this.toRest(t);
		seqtrak.read(this.paramsOf(t));
		onChange.value(t)
	}
	leaveSound { |t|
		if(current[t].notNil) { this.targetsOf(t).keys.do { |p| layers.release(p, \macro) } };
		waiting.remove(t); current.removeAt(t); targets.removeAt(t)
	}

	// The insert effect or the LFO's sync has changed, so other settings are moved.
	decide { |t|
		var old = targets.removeAt(t) ? IdentityDictionary.new, new = this.targetsOf(t);
		old.keys.do { |p| if(new[p].isNil) { layers.release(p, \macro) } };
		seqtrak.read(new.keys.select { |p| seqtrak.get(p).isNil });
		if(this.isMoved(t)) { this.apply(t) };
		onChange.value(t)
	}

	// "cut:-40:40" or "lev@sub:-60:40". With five values it is Shape, which also has places in between.
	move { |text, elements|
		var c = text.split($:), what = c[0].split($@), ends = if(c[1].includes($/)) { c[1].split($/) } { c.drop(1) };
		^(target: what[0], ends: ends, both: c[1].includes($/) or: { c[1] != "0" },
			elements: what[1] !? { |role| elements.selectIndices { |e| role == "all" or: { e == role } } + 1 })
	}
	// [percent of the strip, change]. An end can also be "=127": towards that value.
	points { |ends, middle|
		var home = if(middle) { 50 } { 0 }, start;
		if(ends.size == 5) { ^ends.collect { |e, i| [i * 25, e] } };
		start = home.max((ends[2] ? "0").asInteger);
		^[[0, ends[0]], [home, "0"], [start, "0"], [100, ends[1]]].select { |p, i| i != 0 or: { middle } }
	}

	// Which settings are moved by what: setting -> list of [strip from 0, move]. Boost is strip 8 here.
	targetsOf { |t|
		var out = targets[t], add, synced;
		if(out.notNil) { ^out };
		out = IdentityDictionary.new;
		if(current[t].isNil or: { deciding[t].any { |p| seqtrak.get(p).isNil } }) { ^out };
		add = { |p, i, m| p !? { out[p] = (out[p] ?? { List.new }).add([i, m]) } };
		synced = seqtrak.get(deciding[t][0]) == 1;
		current[t][\strips].do { |s, i| s[\moves].do { |m|
			var path = rules[\target][m[\target]][1];
			case
			{ m[\target] == "ins1" } { this.slider(t).do { |p| add.(p, i, m) } }
			// An LFO in time with the beat has another setting for its speed. Only Motion speed may move that.
			{ m[\target] == "lspd" and: { synced } } { if(s[\code] == "spd") { add.(this.param(t, "sound/lfo/tempo_speed"), i, m) } }
			{ m[\elements].notNil } { m[\elements].do { |e| add.(this.param(t, path.replace("{e}", e.asString)), i, m) } }
			{ add.(this.param(t, path), i, m) }
		} };
		current[t][\boost] !? { |list|
			["3bandeq_low_gain", "3bandeq_mid_gain", "3bandeq_high_gain", "volume"].do { |n, k| add.(this.param(t, "sound/" ++ n), 8, list[k]) }
		};
		targets[t] = out;
		^out
	}
	// What the first of the SEQTRAK's three sliders moves in the insert effect
	slider { |t| ^(1..24).collect { |k| this.param(t, "sound/insertion_a/parameter/" ++ k) }
		.select { |p| p.notNil and: { seqtrak.valueOf(p) !? { |v| v.sliders.includes(1) } ? false } } }

	// --- moving ---

	apply { |t|
		if(current[t].isNil) { ^this };
		if(resting.includes(t)) { ^waiting.add(t) };
		if(this.isMoved(t).not) { waiting.remove(t); ^this.targetsOf(t).keys.do { |p| layers.release(p, \macro) } };
		if(this.isKnown(t).not) { waiting.add(t); ^seqtrak.read(this.paramsOf(t).select { |p| seqtrak.get(p).isNil }) };
		waiting.remove(t);
		this.targetsOf(t).keysValuesDo { |p, list|
			if(list.any { |x| var c = this.stripsOf(t)[x[0]]; seqtrak.get(c) != c.rest }) {
				layers.hold(p, \macro, { |own| this.at(t, p, list, own) })
			} { layers.release(p, \macro) }
		}
	}

	// The value of a setting that is at own without the strips
	at { |t, p, list, own|
		var v = seqtrak.valueOf(p), insert = p.effectNumber > 0, change;
		if(v.isNil or: { current[t].isNil }) { ^own };
		if(insert) { own = v.norm(own) * 127 };    // the tables have the slider's value
		change = list.sum { |x| if(x[0] == 8) { seqtrak.get(boosts[t]) / 127 * x[1] } { this.change(t, x[0], x[1], own, p) } };
		^if(insert) { v.unnorm(own + change / 127) } { v.clip(own + change) }
	}

	// Where the strip is, in percent. The middle is a little wider than one step, as for all strips.
	place { |t, i|
		var s = current[t][\strips][i], x = this.percent(s, seqtrak.get(strips[t][i]));
		^if(x > s[\home]) { x - s[\home] * (s[\safe] - s[\home]) / (100 - s[\home]) + s[\home] } { x }
	}

	percent { |s, raw| ^if(s[\home] == 50) { if(raw < 64) { raw.min(60) / 1.2 } { (raw.max(67) - 67) / 1.2 + 50 } } { raw / 1.27 } }

	change { |t, i, m, own, p|
		var s = current[t][\strips][i], x = this.place(t, i), pts = m[\points], k, a, b, low = p.value.min, high = p.value.max, synced, value;
		synced = m[\target] == "lspd" and: { p.path.asString.endsWith("tempo_speed") };
		if(synced) { low = 0; high = 63 };
		if(p.effectNumber > 0) { low = 0; high = 127 };
		value = { |pt|
			// The character favours the short or the slow half of Shape.
			var f = factors[if(s[\code] == "shp" and: { pt[0] < 50 }) { 5 - s[\depth] } { s[\depth] - 1 }];
			(own + if(pt[1][0] == $=) { pt[1].drop(1).asInteger - own * f.min(1) } { pt[1].asInteger * f }).clip(low, high)
		};
		k = pts.detectIndex { |pt| pt[0] >= x } ? (pts.size - 1);
		b = pts[k]; a = pts[(k - 1).max(0)];
		x = if(b[0] == a[0]) { value.(b) } { value.(a) + (value.(b) - value.(a) * (x - a[0]) / (b[0] - a[0])) } - own;
		^if(synced) { x / 28 * 6 } { x }    // 5 is 1/16, 24 is 8 bars
	}

	text { |s, x|
		var n = this.percent(s, x * 127);
		n = if(s[\home] == 50) { n * 2 - 100 } { n }.round.asInteger;
		if(s[\home] == 0) { ^n.asString ++ "%" };
		if(n == 0) { ^"as it is" };
		if(s[\code] == "shp") { ^if(n.abs < 25) { "to " ++ stations[if(n < 0) { 1 } { 3 }] } { stations[case { n < -75 } { 0 } { n < 0 } { 1 } { n <= 75 } { 3 } { 4 }] } ++ " " ++ n.abs ++ "%" };
		^if(n > 0) { "+" } { "" } ++ n ++ "%"
	}
}
