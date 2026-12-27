// A setting that isn't on the SEQTRAK. It behaves like one, so strips, movements and moments work with it as with any other.
// momentary: it is only moved for a while, and rests otherwise.
OwnParam : SeqtrakParam {
	var <track, <momentary, <rest, <>action;

	// start: for a setting whose rest isn't at 0: a function that returns where a finger begins, 0 to 127
	*new { |path, track, momentary, unit, action, start|
		var rest = if(start.notNil) { -1 } { 0 };
		^super.new(path.asSymbol, nil, 1, \u7, true, \none, 0, OwnValue([rest.asString, "127", "number", "1", "0", unit, "", "", ""], nil).start_(start))
			.setOwn(track, momentary, rest, action)
	}
	// A setting that stays where it is left. asText: a function of its place from 0 to 1. centred: it rests in the middle.
	*lasting { |path, track, asText, centred, action|
		^super.new(path.asSymbol, nil, 1, \u7, true, \none, 0, OwnValue(["0", "127", "number", "1", "0", "", "", "", ""], nil).asText_(asText).centred_(centred))
			.setOwn(track, false, if(centred) { 64 } { 0 }, action)
	}
	setOwn { |argTrack, argMomentary, argRest, argAction| track = argTrack; momentary = argMomentary; rest = argRest; action = argAction }
	setRest { |raw| rest = raw }
	isOwn { ^true }
	// Makes it known by its path, at rest.
	addTo { |seqtrak| seqtrak.table.add(this); seqtrak.store(this, rest) }
}

OwnValue : SeqtrakValue {
	var <>start, <>asText, <>centred = false;
	// The visualizer counts 60 to 67 as the exact middle of a centred control.
	place { |raw| ^if(raw < 0) { start.value ? 0 } { raw } }
	norm { |raw| raw = this.place(raw); ^if(centred and: { raw.inclusivelyBetween(60, 67) }) { 0.5 } { raw / 127 } }
	unnorm { |norm| ^(norm.clip(0.0, 1.0) * 127).round.asInteger }
	text { |raw| if(asText.notNil) { ^asText.(this.norm(raw)) }; ^if(unit == "%") { (this.place(raw) / 1.27).round.asInteger.asString ++ "%" } { raw.asString } }
}

// The master and VJ channels: strips for the SEQTRAK's five master effect knobs, for reverb, delay and insert effect of
// all tracks together, and for eight controls of the visualizer.
//
// The knobs and the insert effects are moved with the same controls that the SEQTRAK's own sliders use, so it decides
// what they do. As one can change several settings of an effect, these are kept beforehand and written back at the end.
Master {
	classvar <>last = 10;    // the sampler stays out
	classvar <>interval = 0.02;    // the shortest time between two changes of all tracks
	classvar sliders, <vjControls;
	var <seqtrak, <layers;
	var <knobs, <reverb, <delay, <insert, <vj;
	var <>onControl;    // sends a control to the SEQTRAK: channel from 0, number, value
	var <>onKnob;    // a master effect knob has moved: control number, value. Not for punch-ins
	var <>onVJ;    // a VJ control has moved: 0 to 7, value
	var <>onBlack;    // the Shutter was closed: that switches off all pads of the visuals
	var <>onReady;    // the effects' settings are known
	var <>extras;    // a function that returns other settings that have to be known
	var <bypassed = false, <alone = false, muted, insertsMoved = false;
	var types, movedVJ, told, saved, moving, latest, sentAt, asked, looking = true, ready = false, tail;

	*initClass {
		// What the sliders of an effect change, from Yamaha's lists of presets: the first letters of its settings.
		sliders = [
			[["SPX"], ["Dry/Wet", "Reverb Time", "LPF Cutoff"]], [["GATED", "REVERSE"], ["Dry/Wet", "Room Size", "LPF Cutoff"]],
			[["PHASER"], ["LFO Depth", "LFO Speed", "Feedback Level"]], [["BIT CRUSHER"], ["Sample Rate", "Bit", "Dry/Wet"]],
			[["DELAY"], ["Dry/Wet", "Delay Time", "Feedback"]], [["CHORUS", "FLANGER"], ["Dry/Wet", "LFO Speed", "LFO Depth"]],
			[["RING MOD"], ["Dry/Wet", "Osc", "LFO Depth"]], [["SLICE"], ["Dry/Wet", "Gate Time", "Divide Type"]],
			[["TALKING"], ["Vowel", "Move Speed", "Drive"]]
		];
		// CC 20 to 27: name, text for a place from 0 to 1, and whether it rests in the middle
		vjControls = {
			var one = { |x| var n = (x * 10).round.asInteger; (n div: 10).asString ++ "." ++ (n % 10) }, whole = { |x| x.round.asInteger };
			[
				["Force", { |v| "x" ++ one.(3 ** (2 * v - 1)) }, true],
				["Double", { |v| var n = whole.(24 * v); if(n == 0) { "off" } { n.asString ++ " cells" } }, false],
				["Kick pressure", { |v| if(v == 0) { "0 cells" } { one.(6 * v) ++ " cells" } }, true],
				["Heat", { |v| var s = if(v < 0.9) { 0.24 / (1 - v).squared }; case { s.isNil } { "endless" } { s < 0.95 } { one.(s) ++ " s" } { whole.(s).asString ++ " s" } }, true],
				["Lag", { |v| var n = whole.(16 * v); switch(n, 0, { "off" }, 16, { "16 (1 bar)" }, { n.asString ++ " steps" }) }, false],
				["Zoom", { |v| "x" ++ one.(1 + (3 * v)) }, false],
				["Hue", { |v| whole.(360 * v).asString ++ " deg" }, false],
				["Shutter", { |v| case { v == 0 } { "open" } { v == 1 } { "BLACK-PADS OFF" } { whole.(100 * v).asString ++ "% closed" } }, false]
			]
		}.value
	}

	*new { |seqtrak, layers| ^super.newCopyArgs(seqtrak, layers).init }

	init {
		told = Set.new; movedVJ = IdentityDictionary.new; saved = IdentityDictionary.new; moving = IdentityDictionary.new; latest = IdentityDictionary.new; sentAt = IdentityDictionary.new;
		asked = IdentityDictionary.new;
		knobs = 5.collect { |k| OwnParam("/master/knob/" ++ (k + 1), 14, true, "%", { |raw| this.moveKnob(k, raw) }, { this.knobPosition(k) }) };
		reverb = OwnParam("/master/reverb", 14, true, "%", { |raw| this.spaced(\reverb, raw, { |v| this.push("sound/reverb_send", v) }) });
		delay = OwnParam("/master/delay", 14, true, "%", { |raw| this.spaced(\delay, raw, { |v| this.push("sound/variation_send", v) }) });
		insert = OwnParam("/master/insert", 14, true, "%", { |raw| this.spaced(\insert, raw, { |v| this.moveInserts(v) }) });
		vj = vjControls.collect { |c, i| OwnParam.lasting("/vj/" ++ (i + 1), 15, c[1], c[2], { |raw| movedVJ[i] = raw; onVJ.value(i, raw); if(i == 7 and: { raw > 125 }) { onBlack.value } }) };
		(knobs ++ [reverb, delay, insert] ++ vj).do { |p| p.addTo(seqtrak) };
		types = (1..3).collect { |n| seqtrak.table.at("/seqtrak/master_effect/" ++ n ++ "/type") }
			++ (1..last).collect { |t| seqtrak.table.at("/seqtrak/track/" ++ t ++ "/sound/insertion_a/type") };
		SystemClock.sched(0.5, { if(looking) { this.look; 0.5 } })
	}
	free { looking = false }

	// name and setting for each strip
	strips { ^knobs.collect { |p, k| [this.knobName(k), p] } ++ [["All reverb", reverb], ["All delay", delay], ["All inserts", insert]] }
	// The visualizer begins at rest. Only what was moved here: the others may have been set elsewhere.
	repeatVJ { movedVJ.keysValuesDo { |i, raw| onVJ.value(i, raw) } }
	vjStrips { ^vj.collect { |p, i| [vjControls[i][0], p] } }

	// --- what the effects are set to ---

	// Everything has to be known before a control can move it. Values are forgotten when another project or sound is
	// loaded, so look for gaps now and then, but only when the SEQTRAK has nothing else to answer.
	look {
		var gaps = types.select { |p| seqtrak.get(p).isNil };
		types.do { |p| gaps = gaps ++ this.settings(p).select { |s| seqtrak.get(s).isNil } };
		if(gaps.isEmpty) {
			gaps = (this.switches ++ this.categories.flat ++ extras.value).select { |p| p.notNil and: { seqtrak.get(p).isNil } };
			if(gaps.isEmpty) { asked.clear };
			this.ask(gaps);
			if(ready.not) { ready = true; onReady.value };
			^this
		};
		ready = false;
		this.ask(gaps)
	}
	ask { |gaps|
		// Not while it opens a project: these would then come before what plays.
		if(seqtrak.pending == 0 and: { seqtrak.isLoading.not }) {
			gaps = gaps.select { |p| (asked[p] ? 0) < 5 }.keep(48);
			gaps.do { |p| asked[p] = (asked[p] ? 0) + 1 };
			seqtrak.read(gaps)
		}
	}
	settings { |type| ^type.siblings.select { |s| s.effectNumber > 0 and: { s.writable } and: { seqtrak.valueOf(s).notNil } } }
	effect { |type| ^seqtrak.table.effectName(seqtrak.get(type) ? 0) }

	keep { |type|
		var values = this.settings(type).collect { |p| [p, seqtrak.get(p)] };
		^if(seqtrak.get(type).isNil or: { values.isEmpty } or: { values.any { |v| v[1].isNil } }) { nil } { (type: seqtrak.get(type), values: values) }
	}

	// The setting that a slider (0 to 2) changes, or nil if that isn't known
	slider { |type, i|
		var name = this.effect(type), found = sliders.detect { |s| s[0].any { |n| name.contains(n) } };
		^found !? { this.settings(type).detect { |p| seqtrak.name(p).beginsWith(found[1][i]) } }
	}

	effectOf { |k| ^types[(k - 2).max(0)] }    // knobs 1 to 3 belong to the first effect
	knobName { |k|
		var type = this.effectOf(k), p = if(k < 3) { this.slider(type, k) };
		^if(k > 2) { this.effect(type) } { "FX1 " ++ (p !? { seqtrak.name(p).replace(" Balance", "").replace(" Cutoff Frequency", "") } ? (k + 1)) }
	}

	// Where a knob is now, as far as its effect tells. A filter that is dry rests at its open end.
	// While it is moved, where it was before.
	knobPosition { |k|
		var type = this.effectOf(k), name = this.effect(type), all = this.settings(type);
		var get = { |start| all.detect { |p| seqtrak.name(p).beginsWith(start) } }, p;
		var now = { |p| (saved[type] !? { saved[type][\values].detect { |v| v[0] === p } } ?? { [p, seqtrak.get(p)] })[1] };
		if(name == "CONTROL FILTER" or: { name == "VCM MINI FILTER" }) {
			var kind = get.(if(name == "CONTROL FILTER") { "Filter Type" } { "Type" }), dry = get.("Dry/Wet");
			if((dry !? { now.(dry) } ? 1) <= 1) { ^if((now.(kind) !? { |raw| seqtrak.valueOf(kind).text(raw) } ? "").beginsWith("HPF")) { 0 } { 127 } };
			p = get.("Cutoff")
		} { p = this.slider(type, if(k < 3) { k } { 0 }) };
		^((p !? { now.(p) !? { |raw| seqtrak.valueOf(p).norm(raw) } } ? 0) * 127).round.asInteger
	}

	// --- moving them ---

	moveKnob { |k, raw|
		var type = this.effectOf(k), others;
		if(raw >= 0) {
			saved[type] ?? { this.takeOver(type) };
			if(saved[type].isNil) { ^this };    // not known yet: it couldn't be put back
			moving[knobs[k]] = raw;
			this.sendKnob(k, raw);
			^this
		};
		if(moving.removeAt(knobs[k]).isNil) { ^this };
		others = knobs.select { |p, i| this.effectOf(i) === type and: { moving[p].notNil } };
		if(others.isEmpty) { onControl.value(0, 102 + k, this.knobPosition(k)) };    // at once, then exactly
		this.restore(type, saved[type], saved[type][\values].collect(_[0]), others.isEmpty);
		if(others.isEmpty) { seqtrak.unguard(saved[type][\values].collect(_[0])) };
		if(told.includes(k)) { told.remove(k); onKnob.value(102 + k, this.knobPosition(k)) };
		if(others.isEmpty) { saved.removeAt(type) } { seqtrak.unexpect(saved[type][\values].collect(_[0])); others.do { |p| this.sendKnob(knobs.indexOf(p), moving[p]) } }
	}
	// Remembers what an effect is set to, and leaves it to a control.
	takeOver { |type|
		var list;
		saved[type] = saved[type] ?? { this.keep(type) };
		if(saved[type].isNil) { ^this };
		list = saved[type][\values].collect(_[0]);
		seqtrak.unexpect(list); seqtrak.guard(list)
	}
	sendKnob { |k, raw|
		onControl.value(0, 102 + k, raw);
		if((layers.top(knobs[k]) ? "").asString.beginsWith("punch").not) { told.add(k); onKnob.value(102 + k, raw) }
	}

	restore { |type, photo, list, inLine = false|
		if(seqtrak.get(type) != photo[\type]) { ^this };    // another effect by now
		photo[\values].do { |v| if(list.includes(v[0])) { seqtrak.resend(v[0], v[1], inLine) } }
	}

	// The first slider of every track's insert effect. What it is known to change comes back at once, everything else
	// a few at a time, so that notes aren't held up.
	moveInserts { |raw|
		var rest, done = 0;
		tail = nil;
		if(raw > 0) {
			if(insertsMoved.not) { insertsMoved = true; (1..last).do { |t| this.takeOver(types[t + 2]) } };
			^(1..last).do { |t|
				var type = types[t + 2];
				saved[type] ?? { this.takeOver(type) };
				if(saved[type].notNil) { onControl.value(t - 1, 107, raw) }
			}
		};
		rest = List.new; insertsMoved = false;
		(1..last).do { |t|
			var type = types[t + 2], photo = saved[type], known = this.slider(type, 0);
			photo !? {
				known !? { this.restore(type, photo, [known]); seqtrak.unguard([known]) };
				photo[\values].do { |v| if(v[0] !== known) { rest.add([type, photo, v[0]]) } }
			}
		};
		tail = rest;
		SystemClock.sched(0, {
			if(tail !== rest) { nil } {
				min(2, rest.size - done).do { var r = rest[done]; done = done + 1; this.restore(r[0], r[1], [r[2]]); seqtrak.unguard([r[2]]) };
				if(done < rest.size) { 0.008 } { (1..last).do { |t| saved.removeAt(types[t + 2]) }; tail = nil; nil }
			}
		})
	}

	// Every track from its own value towards the maximum
	push { |path, amount|
		(1..last).do { |t|
			var p = seqtrak.table.at("/seqtrak/track/" ++ t ++ "/" ++ path), below = layers.below(p, \master);
			if(amount == 0) { layers.release(p, \master) } {
				below !? { layers.hold(p, \master, (below + (p.value.max - below * amount / 127)).round.asInteger) }
			}
		}
	}

	// --- mute and solo ---

	switches { ^(1..3).collect { |n| seqtrak.table.at("/seqtrak/master_effect/" ++ n ++ "/on_off") } }
	categories { ^(8..10).collect { |t| ["category_group", "category"].collect { |name| seqtrak.table.at("/seqtrak/track/" ++ t ++ "/sound/" ++ name) } } }

	// Mute: the first three effects of the master are switched off, and later on again if they were.
	bypass { |on|
		bypassed = on;
		this.switches.do { |p| if(on) { layers.hold(p, \bypass, 0) } { layers.release(p, \bypass) } }
	}

	// The first three effects of the master so that they aren't heard, and their knobs still work. Not the compressor.
	// Returns the numbers of effects that have nothing neutral, such as an amplifier, or nil if they aren't known yet.
	reset {
		var stay = List.new;
		if(types.keep(3).any { |type| seqtrak.get(type).isNil }) { ^nil };
		types.keep(3).do { |type, i|
			var list = this.neutral(type);
			if(list.isEmpty) { stay.add(i + 1) };
			list.do { |n|
				// While a control moves it, this is where it goes back to.
				if(saved[type].notNil) { saved[type][\values].do { |v| if(v[0] === n[0]) { v[1] = n[1] } } } { if(seqtrak.get(n[0]) != n[1]) { seqtrak.resend(n[0], n[1], true) } }
			}
		};
		^stay.asArray
	}
	// Switched off if it has a switch for that, as its knob doesn't change how dry it is. Otherwise dry.
	neutral { |type|
		var all = this.settings(type), named = { |names| all.select { |p| names.any { |n| seqtrak.name(p).beginsWith(n) } } }, found;
		found = all.select { |p| #["Repeat", "Break", "Freeze"].includesEqual(seqtrak.name(p)) };
		if(found.isEmpty) { found = named.(["Dry/Wet"]) };
		if(found.isEmpty) { found = named.(["Mix"]).select { |p| seqtrak.name(p) == "Mix" } };
		if(found.notEmpty) { ^found.collect { |p| [p, seqtrak.valueOf(p).min] } };
		^named.(["LPF/HPF Cutoff"]).collect { |p| [p, 256] }    // open
	}

	// Solo: only kick and bass. The bass is every synth with a sound from the category Bass, otherwise SYNTH1.
	// A sound that was never given a category says Drum.
	basses { var list = (8..10).select { |t| var c = this.categories[t - 8].collect { |p| seqtrak.get(p) }; (c[0] ? 0) > 0 and: { c[1] == 0 } }; ^if(list.isEmpty) { [8] } { list } }
	solo { |on|
		alone = on;
		if(on) {
			muted = ((2..11).reject { |t| this.basses.includes(t) }).collect { |t| seqtrak.table.at("/seqtrak/track/" ++ t ++ "/mute") };
			muted.do { |p| layers.hold(p, \alone, 125) }
		} { muted.do { |p| layers.release(p, \alone) }; muted = nil }
	}

	// The last value always counts, and letting go doesn't wait.
	spaced { |key, raw, f|
		var now = Main.elapsedTime, due = (sentAt[key] ? 0) + interval, waits = latest[key].notNil;
		latest[key] = raw;
		if(raw == 0 or: { waits.not and: { now >= due } }) { latest.removeAt(key); sentAt[key] = now; ^f.(raw) };
		if(waits.not) {
			SystemClock.sched(due - now, { latest.removeAt(key) !? { |v| sentAt[key] = Main.elapsedTime; f.(v) }; nil })
		}
	}

	// Another project: nothing to put back.
	forget {
		saved.do { |photo| photo !? { seqtrak.unguard(photo[\values].collect(_[0])) } };
		told.clear; saved.clear; moving.clear; latest.clear; asked.clear; tail = nil; ready = false; insertsMoved = false;
		(this.switches ++ muted).do { |p| layers.drop(p) }; bypassed = false; alone = false; muted = nil;
		["sound/reverb_send", "sound/variation_send"].do { |path| (1..last).do { |t| layers.drop(seqtrak.table.at("/seqtrak/track/" ++ t ++ "/" ++ path)) } };
		(knobs ++ [reverb, delay, insert]).do { |p| layers.drop(p); seqtrak.store(p, p.rest) }
	}
}
