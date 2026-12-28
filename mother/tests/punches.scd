// Punch-ins on the tracks of a page, pumping, mute and solo of the master, and settings that come back even if messages get lost.
(
var passed = 0, failed = 0, played = List.new, sent = List.new, knobs = List.new, visuals = List.new;
var x = Seqtrak.new, sim = SeqtrakSimulator(x), osc = SeqtrakOSC(x), apc = APC64.new, asim = APC64Simulator(apc), u, m;
var check = { |what, value, expected|
	if(value == expected) { passed = passed + 1 } { failed = failed + 1; "FAILED %: got %, expected %".format(what, value.asCompileString, expected.asCompileString).postln }
};
var settle = { 0.05.wait; while { x.pending > 0 } { 0.02.wait }; 0.05.wait };
var press = { |note, channel = 0| apc.noteOn(channel, note, 127); apc.noteOff(channel, note) };
var at = { |path| x.table.at("/seqtrak/" ++ path) };
var put = { |path, raw| var p = at.(path); sim.memory[p.address] = p.encode(raw) };
var mem = { |path| var p = at.(path); p.decode(sim.memory[p.address]) };
var type = { |slot, name| x.table.slotTypes[slot].detect { |r| x.table.effectName(r) == name } };
var text = { [asim.text[0], asim.text[1]] };
var light = { |path| apc.get(path ++ "/light") };
var down = { |i| apc.noteOn(0, 82 + i, 127); apc.bend(i, 8000) }, by = { |i, part| apc.bend(i, 8000 + (part * 16383).asInteger) }, lift = { |i| apc.noteOff(0, 82 + i) };
var ticks = { |n| n.do { x.tick } };
{ try {
	Swipe.fine = 1; Swipe.reach = 1;    // strips move by exactly the distance, the curve has its own test: swipes.scd
	(1..11).do { |t| put.("track/%/sound/reverb_send".format(t), 20 + t); put.("track/%/sound/variation_send".format(t), 0); put.("track/%/volume".format(t), 100);
		put.("track/%/sound/insertion_a/type".format(t), type.(\single, if(t == 1) { "CLASSIC COMPRESSOR" } { "SLICE" }));
		put.("track/%/sound/insertion_a/parameter/10".format(t), 40 + t); put.("track/%/sound/insertion_a/parameter/1".format(t), 6) };
	put.("master_effect/1/type", type.(\master1, "SPX ROOM")); put.("master_effect/1/parameter/10", 31); put.("master_effect/1/parameter/1", 30);
	put.("master_effect/2/type", type.(\master2, "CONTROL FILTER")); put.("master_effect/2/parameter/1", 1); put.("master_effect/2/parameter/2", 90); put.("master_effect/2/parameter/10", 1);
	put.("master_effect/3/type", type.(\master3, "BEAT REPEAT")); put.("master_effect/3/parameter/1", 0); put.("master_effect/3/parameter/2", 4);
	put.("usb_in/volume", 90); put.("usb_in/reverb_send", 11); put.("audio_in/volume", 70); put.("project/tempo", 120);
	put.("master_effect/4/type", type.(\master4, "MULTI BAND COMP")); put.("master_effect/4/on_off", 0); put.("master_effect/4/side_chain_part", 127);
	[1 -> 5, 2 -> 100, 3 -> 2, 4 -> 40, 5 -> 5, 6 -> 80, 7 -> 7, 8 -> 30, 9 -> 5, 10 -> 100, 11 -> 2, 12 -> 37, 15 -> 3, 16 -> 0].do { |a| put.("master_effect/4/parameter/" ++ a.key, a.value) };
	(1..3).do { |n| put.("master_effect/%/on_off".format(n), [1, 0, 1][n - 1]) };
	(1..11).do { |t| put.("track/%/sound/insertion_b/type".format(t), 1711); put.("track/%/sound/insertion_b/parameter/1".format(t), 256); put.("track/%/sound/aeg_decay_time".format(t), 64); put.("track/%/sound/aeg_release_time".format(t), 64); put.("track/%/mute".format(t), 0) };
	(1..9).do { |t| put.("track/%/sound/pitch_bend_range_upper".format(t), 66); put.("track/%/sound/pitch_bend_range_lower".format(t), 62) }; put.("dx/pitch_bend_sensitivity", 66);
	apc.check; 0.3.wait;
	u = Surface(x, apc, { |channel, note, velocity| played.add([channel, note, velocity]) }); m = u.master;
	// The knobs change settings on the device. It reports these, and repeats the control.
	m.onControl = { |channel, number, value|
		sent.add([channel, number, value]);
		switch(number, 102, { put.("master_effect/1/parameter/10", value.max(1)) }, 103, { put.("master_effect/1/parameter/1", (value * 69 / 127).asInteger) },
			105, { put.("master_effect/2/parameter/2", value); put.("master_effect/2/parameter/10", 127) }, 106, { put.("master_effect/3/parameter/1", (value > 0).binaryValue); put.("master_effect/3/parameter/2", 8) },
			107, { put.("track/%/sound/insertion_a/parameter/%".format(channel + 1, if(channel == 0) { 1 } { 10 }), value.max(1).min(if(channel == 0) { 10 } { 127 })) });
		switch(number, 102, { ["master_effect/1/parameter/10"] }, 103, { ["master_effect/1/parameter/1"] }, 104, { [] }, 105, { ["master_effect/2/parameter/2", "master_effect/2/parameter/10"] },
			106, { ["master_effect/3/parameter/1", "master_effect/3/parameter/2"] }, 107, { ["track/%/sound/insertion_a/parameter/%".format(channel + 1, if(channel == 0) { 1 } { 10 })] })
			.do { |path| sim.report(at.(path).address) };
		SystemClock.sched(0.002, { x.control(channel, number, value); nil })
	};
	m.onKnob = { |number, value| knobs.add([number, value]) };
	m.onVJ = { |i, value| visuals.add([i, value]) };
	settle.value; 4.do { 0.55.wait; settle.value };
	check.("all settings known", (m.keep(at.("master_effect/3/type")).notNil and: { (1..10).every { |t| m.keep(at.("track/%/sound/insertion_a/type".format(t))).notNil } }), true);
	check.("nothing sent at the start", [sent.size, knobs.size, visuals.size], [0, 0, 0]);

	{
		var bends = List.new, told = List.new, lost = 0, all, before, vals, hold = { |c| apc.noteOn(0, 64 + c, 127) }, let = { |c| apc.noteOff(0, 64 + c) }, tr = { |path, list| list.collect { |t| mem.("track/%/sound/%".format(t, path)) } };
		var comp = { [mem.("master_effect/4/side_chain_part"), mem.("master_effect/4/on_off")] ++ [2, 3, 4, 5, 8, 12, 15].collect { |k| mem.("master_effect/4/parameter/" ++ k) } }, mutes = { (1..11).collect { |t| mem.("track/%/mute".format(t)) } }, on = { (1..4).collect { |n| mem.("master_effect/%/on_off".format(n)) } };
		u.pagePunches.onBend = { |channel, value| bends.add([channel, value]) }; u.onPunch = { |n, on| told.add([n, on]) };
		all = { x.table.params.reject { |p| p.isOwn or: { p.isText } }.collect { |p| sim.memory[p.address] } };
		4.do { 0.55.wait; settle.value }; check.("all known", u.pagePunches.needs.select { |p| x.get(p).isNil }.collect(_.path), []);
		before = all.value; press.(111);

		// Drum page: high-pass, short, pitch, pumping
		hold.(0); ticks.(96); check.("high-pass", [tr.("insertion_b/parameter/1", [1, 7, 8]), text.value[0]], [[410, 410, 256], "High-pass"]); let.(0); check.("open", tr.("insertion_b/parameter/1", (1..11)), 256 ! 11);
		hold.(1); ticks.(48); vals = tr.("aeg_decay_time", [1, 8]); ticks.(48); check.("short grows", [vals[0].inclusivelyBetween(30, 45), tr.("aeg_decay_time", [1, 7, 8]), tr.("aeg_release_time", [1, 7, 8])], [true, [12, 12, 64], [12, 12, 64]]); let.(1); check.("long again", tr.("aeg_decay_time", (1..11)) ++ tr.("aeg_release_time", (1..11)), 64 ! 22);
		bends.clear; hold.(2); check.("octave set", tr.("pitch_bend_range_upper", [1, 7, 8]), [76, 76, 66]); ticks.(48); vals = bends.last[1]; ticks.(48); check.("slides up", [vals, bends.last, bends.collect(_[0]).asSet.size], [12288, [6, 16383], 7]);
		bends.clear; let.(2); check.("pitch back", [bends.asArray, tr.("pitch_bend_range_upper", (1..9)), tr.("pitch_bend_range_lower", (1..9))], [(0..6).collect { |c| [c, 8192] }, 66 ! 9, 62 ! 9]);
		vals = comp.value; hold.(3); check.("pumping", comp.value, [0, 1, 100, 4, 37, 9, 30, 37, 14]); let.(3); check.("compressor back", comp.value, vals);
		check.("told", told.asArray, (0..3).collect { |n| [[n, true], [n, false]] }.flatten(1)); told.clear;

		// Synth page: the sampler stays out
		u.selectPage(1); settle.value; hold.(1); ticks.(96); check.("low-pass", [tr.("insertion_b/parameter/1", [7, 8, 10, 11]), text.value[0]], [[256, 102, 102, 256], "Low-pass"]);
		hold.(0); ticks.(96); check.("the newer filter wins", tr.("insertion_b/parameter/1", [8]), [410]); let.(0); check.("then the older", tr.("insertion_b/parameter/1", [8]), [102]); let.(1); check.("both gone", tr.("insertion_b/parameter/1", [8]), [256]);
		bends.clear; hold.(2); ticks.(6); check.("octave up", [bends.last, bends.collect(_[0]).asSet.size, mem.("dx/pitch_bend_sensitivity")], [[9, 16383], 3, 76]);
		hold.(3); ticks.(6); check.("down wins", bends.last, [9, 0]); let.(3); check.("up again", [bends.last, mem.("dx/pitch_bend_sensitivity")], [[9, 16383], 76]); let.(2); check.("in tune", [bends.last, mem.("dx/pitch_bend_sensitivity")], [[9, 8192], 66]);
		check.("told too", told.collect(_[0]).asSet, Set[8, 9, 10, 11]);
		hold.(3); ticks.(3); u.endPunches; let.(3); check.("a launch ends it", bends.last, [9, 8192]);
		0.6.wait; settle.value; check.("the SEQTRAK is as before", all.value, before);

		// Lost messages: every third one that sets something doesn't arrive, but never more than three in a row for one setting, as it is sent five times. All must be back in the end, and stay known.
		{
			var n = 0, usual = x.send, known, row = Dictionary.new;
			x.send = { |b|
				var sets = b.size > 10 and: { (b[2] & 255) == 16r10 }, a = if(sets) { b[6..8].asArray.asString.asSymbol };
				if(sets and: { n = n + 1; n % 3 == 0 } and: { (row[a] ? 0) < 3 }) { lost = lost + 1; row[a] = (row[a] ? 0) + 1 } { if(sets) { row[a] = 0 }; usual.(b) }
			};
			2.do { |page|
				u.selectPage(page); settle.value;
				8.do { |c| hold.(c); 8.do { ticks.(12); 0.05.wait }; let.(c); 0.1.wait };
				// Several at once, with changes in between
				hold.(0); hold.(4); hold.(7); ticks.(40); 0.4.wait; settle.value; let.(4); hold.(5); ticks.(30); 0.35.wait; let.(0); let.(7); let.(5); 0.1.wait; hold.(6); ticks.(20); let.(6)
			};
			2.5.wait; while { x.pending > 0 } { 0.05.wait }; 0.4.wait; settle.value;
			known = x.table.params.select { |p| p.isOwn.not and: { p.isText.not } and: { x.get(p).notNil } and: { p.encode(x.get(p)) != sim.memory[p.address] } }.collect(_.path);
			check.("many were lost", lost > 200, true); check.("all is back", x.table.params.reject { |p| p.isOwn or: { p.isText } }.select { |p, i| sim.memory[p.address] != before[i] }.collect(_.path), []); check.("and known", known, []);
			x.send = usual
		}.value;

		// Master mute and solo
		u.selectPage(1); press.(109); settle.value; vals = on.value;
		check.("effects are on", light.("track_control/6"), [3, \full]); press.(69); check.("bypass, not the compressor", [on.value, light.("track_control/6"), text.value], [[0, 0, 0, 0], [3, \dim10], ["MASTER", "effects off"]]);
		press.(69); check.("only those that were on", [on.value, light.("track_control/6")], [vals, [3, \full]]);
		hold.(5); 0.4.wait; hold.(0); let.(0); let.(5); check.("while held", on.value, vals); press.(64);
		press.(110); press.(69); check.("kick and bass", [mutes.value, light.("track_control/6"), light.("button/solo"), text.value[1]], [[0] ++ (125 ! 6) ++ [0, 125, 125, 125], [3, \full], [1, \pulse4], "kick and bass"]);
		check.("the photo has the normal mutes", u.sections.take.copyRange(11, 21), 0 ! 11);
		press.(109); press.(65); check.("one more", mutes.value[8], 0); press.(110); press.(69); check.("all tracks", [mutes.value, light.("button/solo")], [0 ! 11, [1, \full]]);
		{
			// group and category (0 is Bass) of SYNTH1, SYNTH2 and DX
			var sounds = { |list| list.do { |a, i| ["category_group", "category"].do { |name, k| var p = at.("track/%/sound/%".format(i + 8, name)); sim.memory[p.address] = [a[k]]; x.forget([p]) } }; 1.1.wait; settle.value; u.master.basses };
			check.("no category at all: SYNTH1", u.master.basses, [8]);
			check.("DX has the bass", sounds.([[1, 1], [1, 5], [2, 0]]), [10]);
			check.("two of them", sounds.([[1, 0], [1, 1], [2, 0]]), [8, 10]);
			check.("not a sound without one", sounds.([[0, 0], [1, 0], [2, 1]]), [9])
		}.value;

		press.(69); press.(64); 0.05.wait; check.("a track's solo ends it", [mutes.value, mem.("project/solo_track")], [0 ! 11, 8]); press.(69); 0.05.wait; check.("and the other way", [mem.("project/solo_track"), mutes.value[7..8]], [0, [125, 0]]); press.(69)
	}.value;
} { |e| failed = failed + 1; e.reportError };
"% passed, % failed".format(passed, failed).postln; failed.min(1).exit }.fork(AppClock)
)
