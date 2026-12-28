// The four channels beside the synths, with a simulated SEQTRAK and a simulated APC64: strips of the master and VJ channel.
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
	put.("usb_in/volume", 90); put.("usb_in/reverb_send", 11); put.("audio_in/volume", 70); put.("project/tempo", 0);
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

	// The page
	u.selectPage(1); settle.value;
	check.("track buttons", (1..8).collect { |i| light.("track/" ++ i)[1] }, [\full] ++ (\dim10 ! 6) ++ [\full]);
	check.("column 8 is free", ["track/8", "track_control/8"].collect { |p| light.(p)[0] }, [0, 0]);
	u.selectTrack(12); press.(107); check.("and selects nothing", u.track, 12); press.(105); check.("master", u.track, 14); press.(106); check.("VJ", u.track, 15); u.selectTrack(8);
	check.("mute row: the tracks, the master and the VJ channel", (1..8).collect { |i| light.("track_control/" ++ i)[0] == 0 }, [false, false, false, false, true, false, false, true]);
	check.("no patterns there", [5, 6, 8].collect { |i| light.("pad/" ++ (56 + i)) }, ({ [0, \full] } ! 3));
	press.(108); check.("arm row", (1..8).collect { |i| light.("track_control/" ++ i)[0] == 0 }, [false, false, false, false, false, false, false, true]);
	check.("volume strips", [u.shown[4][1], u.shown[5], u.shown[6], u.shown[7][0]], [at.("usb_in/volume"), nil, nil, "SYNTHS volume"]);
	sim.log.clear; press.(60); press.(4); check.("their pads do nothing", sim.log.count { |b| b[2] == 16 }, 0);
	u.selectTrack(12); u.selectMode(\device); settle.value; check.("input strips", [u.shown.collect(_[0]), x.get(u.shown[2][1]), x.get(u.shown[4][1])], [["USB volume", "USB pan", "USB reverb", "USB delay", "AUX volume", "AUX pan", "AUX reverb", "AUX delay"], 11, 70]);
	down.(0); by.(0, -0.2); lift.(0); check.("USB volume stays", x.get(at.("usb_in/volume")) < 90, true);
	u.playNote(60, 100); u.playNote(60, 0); check.("no notes there", played.size, 0);

	// Master effect knobs
	u.selectTrack(14); settle.value; sent.clear;
	check.("names", u.shown.collect(_[0]), ["FX1 Dry/Wet", "FX1 Reverb Time", "FX1 LPF", "CONTROL FILTER", "BEAT REPEAT", "All reverb", "All delay", "All inserts"]);
	check.("positions", [0, 3, 4, 5].collect { |i| (x.norm(u.shown[i][1]) * 127).round.asInteger }, [30, 127, 0, 0]);
	down.(4); check.("touching changes nothing", sent.size, 0);
	by.(4, 0.25); check.("repeat on", [sent.asArray, mem.("master_effect/3/parameter/2"), text.value], [[[0, 106, 32]], 8, ["BEAT REPEAT", "25%"]]);
	lift.(4); 0.02.wait; check.("and back", [mem.("master_effect/3/parameter/1"), mem.("master_effect/3/parameter/2"), knobs.asArray], [0, 4, [[106, 32], [106, 0]]]);
	sent.clear; knobs.clear; down.(3); by.(3, -0.25); check.("low-pass closes from open", sent.asArray, [[0, 105, 95]]);
	lift.(3); 0.12.wait; check.("open again", [mem.("master_effect/2/parameter/2"), mem.("master_effect/2/parameter/10"), knobs.last], [90, 1, [105, 127]]);
	down.(0); down.(1); by.(0, 0.2); by.(1, 0.1); sent.clear; lift.(1); 0.02.wait;
	check.("two of one effect: the other stays", [mem.("master_effect/1/parameter/1"), sent.asArray.collect(_[1]), mem.("master_effect/1/parameter/10") > 50], [30, [102], true]);
	lift.(0); 0.02.wait; check.("then it returns too", mem.("master_effect/1/parameter/10"), 31);
	// Changed settings are read while it is held: the old ones still come back.
	0.4.wait; settle.value; down.(4); by.(4, 0.3); x.read([at.("master_effect/3/parameter/2")]); settle.value; check.("the known value stays", [x.get(at.("master_effect/3/parameter/2")), mem.("master_effect/3/parameter/2")], [4, 8]); lift.(4); 0.02.wait;
	check.("still the old value", [mem.("master_effect/3/parameter/2"), x.get(at.("master_effect/3/parameter/2"))], [4, 4]);

	// All tracks together
	{
		var rev = { (1..11).collect { |t| mem.("track/%/sound/reverb_send".format(t)) } }, before = rev.value, now;
		var ins = { (1..11).collect { |t| mem.("track/%/sound/insertion_a/parameter/%".format(t, if(t == 1) { 1 } { 10 })) } }, old = ins.value;
		down.(5); by.(5, 0.25); 0.05.wait; now = rev.value; check.("each from its own value", now.keep(10), before.keep(10).collect { |v| (v + (127 - v * 32 / 127)).round.asInteger }); check.("not the sampler", now[10], before[10]);
		check.("photo has the normal values", u.sections.take.copyRange(44, 54), before);
		by.(5, 0.5); by.(5, 1); 0.05.wait; check.("up to the maximum", [rev.value[0] > 126, rev.value[10]], [true, before[10]]);
		lift.(5); 0.02.wait; check.("all back", rev.value, before);
		sent.clear; down.(7); by.(7, 0.4); check.("every insert effect but the sampler's", sent.asArray, 10.collect { |c| [c, 107, 51] }); lift.(7); 0.02.wait;
		check.("known ones at once", ins.value.drop(1), old.drop(1)); 0.4.wait; check.("the rest shortly after", ins.value, old);
		// Again before everything is back
		down.(7); by.(7, 0.4); lift.(7); down.(7); by.(7, 0.3); lift.(7); 0.5.wait; check.("twice in a row", ins.value, old)
	}.value;

	// Movements
	{
		var knob = m.knobs[4], v = u.movements, seen;
		sim.turn("/seqtrak/live/playing", 1); 0.05.wait; x.started; x.tick;
		press.(69); check.("armed", v.armed.includes(14), true);
		ticks.(12); down.(4); by.(4, 0.25); ticks.(24); lift.(4); check.("recorded", [v.length(knob), v.copyAll[knob].count { |r| r == 32 }, v.copyAll[knob].count { |r| r == -1 }], [96, 25, 71]);
		ticks.(96 - (x.ticks % 96)); seen = 96.collect { x.tick; mem.("master_effect/3/parameter/1") }; check.("repeats with the snap back", seen.sum, 25);
		down.(5); by.(5, 0.2); ticks.(5); lift.(5); check.("reverb too", v.has(m.reverb), true);
		// Stopped in the middle of it
		while { x.get(knob) < 0 } { x.tick }; sim.turn("/seqtrak/live/playing", 0); 0.05.wait; x.tick; 0.02.wait; check.("stopping ends it", [x.get(knob), mem.("master_effect/3/parameter/1")], [-1, 0]);
		sim.turn("/seqtrak/live/playing", 1); 0.05.wait;
		// They belong to a moment.
		{
			var s = u.sections, loop = v.copyAll[knob];
			s.clear; s.storeAt(0, 1); v.removeTrack(14); check.("removed", [v.has(knob), x.get(knob)], [false, -1]); s.storeAt(0, 0);
			s.quantum = 6; s.selected[0] = 1; s.launch(0); while { s.waiting.notNil } { x.tick }; check.("launched", v.copyAll[knob], loop);
			s.selected[0] = 0; s.launch(0); while { s.waiting.notNil } { x.tick }; check.("another without", [v.has(knob), x.get(knob)], [false, -1]);
		}.value;
		press.(69)
	}.value;

	// Shift + Mute: neutral for good, and the knobs still work.
	{
		var fx = { |path| mem.("master_effect/" ++ path) }, shifted = { apc.noteOn(0, 120, 127); press.(69); apc.noteOff(0, 120); settle.value }, one = x.table.at("/seqtrak/master_effect/1/type");
		press.(109);
		[["1/parameter/10", 90], ["2/parameter/10", 100], ["3/parameter/1", 1], ["3/parameter/3", 1], ["3/parameter/2", 7]].do { |c| x.set("/seqtrak/master_effect/" ++ c[0], c[1]) };
		u.movements.replace(IdentityDictionary[m.knobs[2] -> (60 ! 96)]); settle.value; 0.4.wait; settle.value;
		apc.noteOn(0, 120, 127); press.(69); apc.noteOff(0, 120); check.("told", text.value, ["MASTER", "FX neutral"]); settle.value; 0.4.wait; settle.value;
		check.("neutral", ["1/parameter/10", "2/parameter/10", "3/parameter/1", "3/parameter/3"].collect(fx), [1, 1, 0, 0]);
		check.("the rest stays", [fx.("3/parameter/2"), fx.("1/parameter/1"), m.bypassed, u.movements.has(m.knobs[2])], [7, 30, false, false]);
		// While a knob is held, it goes back to neutral.
		x.set("/seqtrak/master_effect/1/parameter/10", 90); settle.value; 0.4.wait; settle.value;
		u.layers.hold(m.knobs[0], \finger, 100); shifted.value; u.layers.release(m.knobs[0], \finger); settle.value; 0.4.wait; settle.value; check.("after letting go", fx.("1/parameter/10"), 1);
		x.set(one, type.(\master1, "US COMBO")); settle.value; 0.5.wait; settle.value; apc.noteOn(0, 120, 127); press.(69); apc.noteOff(0, 120); check.("nothing neutral", text.value[1], "FX1 unchanged"); settle.value;
		press.(69); check.("without Shift as before", m.bypassed, true); press.(69); check.("and back", m.bypassed, false);
		x.set(one, type.(\master1, "SPX ROOM")); settle.value; 0.5.wait; settle.value; x.set("/seqtrak/master_effect/1/parameter/10", 31); x.set("/seqtrak/master_effect/1/parameter/1", 30); settle.value; 0.4.wait; settle.value; press.(108)
	}.value;

	// VJ
	u.rebuild; u.selectTrack(15); visuals.clear;
	check.("vj names", u.shown.collect(_[0]), ["Force", "Double", "Kick pressure", "Heat", "Lag", "Zoom", "Hue", "Shutter"]);
	check.("rest", u.shown.collect { |s| x.get(s[1]) }, [64, 0, 64, 64, 0, 0, 0, 0]);
	check.("texts at 0, 64 and 127", u.shown.collect { |s| [0, 64, 127].collect { |r| s[1].value.text(r) } }, [["x0.3", "x1.0", "x3.0"], ["off", "12 cells", "24 cells"], ["0 cells", "3.0 cells", "6.0 cells"],
		["0.2 s", "1 s", "endless"], ["off", "8 steps", "16 (1 bar)"], ["x1.0", "x2.5", "x4.0"], ["0 deg", "181 deg", "360 deg"], ["open", "50% closed", "BLACK-PADS OFF"]]);
	check.("at most 14 characters", u.shown.every { |s| s[0].size < 15 and: { 128.collect { |r| s[1].value.text(r).size }.maxItem < 15 } }, true);
	check.("the middle snaps", [59, 60, 67, 68].collect { |r| m.vj[0].value.norm(r) == 0.5 }, [false, true, true, false]);
	check.("lights", [light.("strip/1")[1], light.("strip/2")[1]], [\bipolar, \bar]);
	down.(7); by.(7, 0.5); lift.(7); check.("stays where it is left", [visuals.last, x.get(m.vj[7]), text.value], [[7, 63], 63, ["Shutter", "50% closed"]]);
	u.selectTrack(14); u.selectTrack(15); check.("also later", (x.norm(m.vj[7]) * 127).round.asInteger, 63);
	press.(70); down.(0); by.(0, 0.2); ticks.(10); lift.(0); check.("vj movement", [u.movements.has(m.vj[0]), x.get(m.vj[0]) == 64], [true, false]);
	u.movements.removeTrack(15); check.("removed: back to where it was", [x.get(m.vj[0]), visuals.last], [64, [0, 64]]);

	// Master punch-ins
	{
		var told = List.new, ctl = u.punches.controls, vals = { ctl.collect { |p| x.get(p) } }, rest = vals.value, seen, all = { (1..3).collect { |n| (1..2).collect { |k| mem.("master_effect/%/parameter/%".format(n, k)) } } }, before, sends, dur;
		u.onPunch = { |n, on| told.add([n, on]) }; settle.value; before = all.value; sends = u.sections.take;
		press.(111); check.("row", (1..8).collect { |i| light.("track_control/" ++ i)[0] }, [45, 45, 45, 45, 3, 3, 3, 3]);
		ticks.(96 - (x.ticks % 96)); knobs.clear;
		8.do { |n|
			var note = 68 + (n % 4), name = MasterPunches.list[n][0];
			u.selectPage(n div: 4); settle.value;
			ticks.(96 - (x.ticks % 96)); apc.noteOn(0, note, 127);
			check.(name ++ " shown", [text.value, light.("track_control/" ++ (note - 63))[1]], [[name, Sections.rateNames[Sections.rates.indexOf(MasterPunches.list[n][1])]], \full]);
			seen = 96.collect { var v = vals.value; x.tick; v };
			check.(name ++ " moves", [seen.asSet.size > #[5, 5, 5, 5, 20, 1, 1, 20][n], seen.flat.every { |v| v.inclusivelyBetween(-1, 127) }], [true, true]);
			switch(n,
				0, { check.("one after the other", [0, 6, 12].collect { |t| seen[t].keep(3) }.collect { |v, i| v[i] }, [127, 127, 0].collect { |v, i| if(m.knobPosition(i) > 63) { 0 } { 127 } }) },
				1, { check.("repeats every half bar", seen.copyRange(6, 47), seen.copyRange(54, 95)) },
				2, { check.("its own lengths", [0, 18, 36, 54].collect { |t| seen[t][0] } .asSet.size, 1) },
				3, { check.("grows", seen[95][5] > seen[10][5], true); check.("low-pass closes further", seen.collect(_[3]).keep(20).minItem > seen.collect(_[3]).drop(76).minItem, true) },
				5, { check.("knobs left alone", seen.flop.keep(5).every { |v| v.asSet.size == 1 }, true) });
			apc.noteOff(0, note); 0.02.wait; check.(name ++ " ends at rest", vals.value, rest)
		};
		check.("told the visualizer", told.asArray, [4, 5, 6, 7, 12, 13, 14, 15].collect { |n| [[n, true], [n, false]] }.flatten(1));
		check.("but not what they change", knobs.size, 0);
		0.6.wait; settle.value; check.("everything is back", [all.value, u.sections.take], [before, sends]);
		// The rate, with the track buttons while it is held
		{
			var states = { |n| n.collect { x.tick; x.get(ctl[3]) }.separate { |a, b| a != b }.size }, usual, slow, quantum = u.sections.quantum;
			u.selectPage(0); settle.value;
			ticks.(96 - (x.ticks % 96)); apc.noteOn(0, 70, 127); check.("rates on the track buttons", (1..8).collect { |i| light.("track/" ++ i) }, 8.collect { |i| [3, if(i == 6) { \full } { \dim10 }] });
			usual = states.(96); press.(105); check.("chosen", [u.punches.rates[2], text.value, light.("track/6")[1], light.("track/7")[1]], [12, ["Polyrhythm", "1/8"], \full, \dim10]);
			ticks.(96 - (x.ticks % 96)); slow = states.(96); check.("half as fast", (usual / slow).round(0.5), 2.0);
			apc.noteOff(0, 70); check.("track buttons are back", [u.track, light.("track/1"), light.("track/7")], [1, [9, \full], [37, \dim10]]);
			apc.noteOn(0, 70, 127); check.("remembered", [text.value, u.punches.rates[3]], [["Polyrhythm", "1/8"], 24]);
			apc.noteOn(0, 71, 127); press.(104); check.("the newest one", [u.punches.rates[2], u.punches.rates[3]], [12, 24]); press.(107); apc.noteOff(0, 71); check.("the other again", [u.punches.rates[3], light.("track/6")[1]], [3, \full]); apc.noteOff(0, 70);
			// On the other page, and with Shift: the track buttons are still for the rate and not for the launches.
			u.selectPage(1); settle.value;
			apc.noteOn(0, 120, 127); apc.noteOn(0, 71, 127); press.(103); check.("with Shift", [u.punches.rates[7], u.sections.quantum], [96, quantum]); press.(102); check.("two bars", u.punches.rates[7], 192); apc.noteOff(0, 71); apc.noteOff(0, 120);
			// Every rate of every one stays in range and ends at rest.
			check.("all rates", 8.collect { |n| Sections.rates.every { |r| var ok; u.punches.setRate(n, r); u.punches.begin(n, 40); ok = 50.collect { x.tick; vals.value }.flat.every { |v| v.inclusivelyBetween(-1, 127) }; u.punches.end(n); 0.02.wait; ok and: { vals.value == rest } } }, true ! 8);
			8.do { |n| u.punches.setRate(n, MasterPunches.list[n][1]) }; 0.6.wait; settle.value
		}.value;
		// Changing the page while one is held
		u.selectPage(0); apc.noteOn(0, 69, 127); u.selectPage(1); check.("held on the other page", [light.("track_control/6"), u.heldMaster], [[3, \dim10], 1]); apc.noteOff(0, 69); 0.02.wait; check.("and ended from there", [u.heldMaster, vals.value], [nil, rest]);
		// Two at once, a finger on a strip above them, and a launch that ends them
		u.selectTrack(14); apc.noteOn(0, 68, 127); apc.noteOn(0, 71, 127); ticks.(7); down.(4); by.(4, 0.1); seen = 24.collect { x.tick; x.get(ctl[4]) }; check.("the finger wins", [seen.asSet.size, knobs.size > 0], [1, true]);
		lift.(4); apc.noteOff(0, 68); ticks.(5); u.endPunches; 0.02.wait; check.("all ended", [vals.value, light.("track_control/8")], [rest, [3, \dim10]]); apc.noteOff(0, 71);
		knobs.clear; apc.noteOn(0, 69, 127); ticks.(20); u.letGo; check.("unplugged", [vals.value, knobs.size], [rest, 0]);
		// How long a tick takes with the busiest one
		apc.noteOn(0, 71, 127); m.onControl = {}; sends = { { 192.do { x.tick } }.bench(false) / 0.192 }; dur = sends.value; apc.noteOff(0, 71); "a tick takes % ms with Saws, % without".format(dur.round(0.01), sends.value.round(0.01)).postln;
		0.6.wait; settle.value; u.onPunch = nil; press.(109)
	}.value;

	// Another project while a knob is held: nothing of the old one is written.
	u.selectTrack(14); down.(4); by.(4, 0.2); sim.log.clear; sim.turn("/seqtrak/live/project", 3); 0.02.wait;
	check.("forgotten", [x.get(m.knobs[4]), sim.log.count { |b| b[2] == 16 }], [-1, 0]); lift.(4);
	settle.value; 4.do { 0.55.wait; settle.value }; check.("known again", m.keep(at.("master_effect/3/type")).notNil, true)
} { |e| failed = failed + 1; e.reportError };
"% passed, % failed".format(passed, failed).postln; failed.min(1).exit }.fork(AppClock) )
