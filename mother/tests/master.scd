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
	(1..11).do { |t| put.("track/%/sound/reverb_send".format(t), 20 + t); put.("track/%/sound/variation_send".format(t), 0); put.("track/%/volume".format(t), 100);
		put.("track/%/sound/insertion_a/type".format(t), type.(\single, if(t == 1) { "CLASSIC COMPRESSOR" } { "SLICE" }));
		put.("track/%/sound/insertion_a/parameter/10".format(t), 40 + t); put.("track/%/sound/insertion_a/parameter/1".format(t), 6) };
	put.("master_effect/1/type", type.(\master1, "SPX ROOM")); put.("master_effect/1/parameter/10", 31); put.("master_effect/1/parameter/1", 30);
	put.("master_effect/2/type", type.(\master2, "CONTROL FILTER")); put.("master_effect/2/parameter/1", 1); put.("master_effect/2/parameter/2", 90); put.("master_effect/2/parameter/10", 1);
	put.("master_effect/3/type", type.(\master3, "BEAT REPEAT")); put.("master_effect/3/parameter/1", 0); put.("master_effect/3/parameter/2", 4);
	put.("usb_in/volume", 90); put.("usb_in/reverb_send", 11); put.("audio_in/volume", 70); put.("project/tempo", 0);
	apc.check; 0.3.wait;
	u = Surface(x, apc, { |channel, note, velocity| played.add([channel, note, velocity]) }); m = u.master;
	// The knobs change settings on the device, which doesn't tell.
	m.onControl = { |channel, number, value|
		sent.add([channel, number, value]);
		switch(number, 102, { put.("master_effect/1/parameter/10", value.max(1)) }, 103, { put.("master_effect/1/parameter/1", (value * 69 / 127).asInteger) },
			105, { put.("master_effect/2/parameter/2", value); put.("master_effect/2/parameter/10", 127) }, 106, { put.("master_effect/3/parameter/1", 1); put.("master_effect/3/parameter/2", 8) },
			107, { put.("track/%/sound/insertion_a/parameter/%".format(channel + 1, if(channel == 0) { 1 } { 10 }), value.max(1).min(if(channel == 0) { 10 } { 127 })) })
	};
	m.onKnob = { |number, value| knobs.add([number, value]) };
	m.onVJ = { |i, value| visuals.add([i, value]) };
	settle.value; 4.do { 0.55.wait; settle.value };
	check.("all settings known", (m.keep(at.("master_effect/3/type")).notNil and: { (1..10).every { |t| m.keep(at.("track/%/sound/insertion_a/type".format(t))).notNil } }), true);
	check.("nothing sent at the start", [sent.size, knobs.size, visuals.size], [0, 0, 0]);

	// The page
	u.selectPage(1); settle.value;
	check.("track buttons", (1..8).collect { |i| light.("track/" ++ i)[1] }, [\full] ++ (\dim10 ! 7));
	check.("mute row: only the tracks", (1..8).collect { |i| light.("track_control/" ++ i)[0] == 0 }, [false, false, false, false, true, true, true, true]);
	check.("no patterns there", (5..8).collect { |i| light.("pad/" ++ (56 + i)) }, ({ [0, \full] } ! 4));
	press.(108); check.("arm row", (1..8).collect { |i| light.("track_control/" ++ i)[0] == 0 }, [false, false, false, false, false, true, false, false]);
	check.("volume strips", [u.shown[4][1], u.shown[5], u.shown[6], u.shown[7]], [at.("usb_in/volume"), nil, nil, nil]);
	sim.log.clear; press.(60); press.(4); check.("their pads do nothing", sim.log.count { |b| b[2] == 16 }, 0);
	u.selectTrack(12); u.selectMode(\device); settle.value; check.("input strips", [u.shown.collect(_[0]), x.get(u.shown[2][1]), x.get(u.shown[4][1])], [["USB volume", "USB pan", "USB reverb", "USB delay", "AUX volume", "AUX pan", "AUX reverb", "AUX delay"], 11, 70]);
	down.(0); by.(0, -0.2); lift.(0); check.("USB volume stays", x.get(at.("usb_in/volume")) < 90, true);
	u.selectTrack(13); check.("engine", [text.value, u.shown], [["ENGINE", "not built yet"], nil ! 8]);
	u.playNote(60, 100); u.playNote(60, 0); check.("no notes there", played.size, 0);

	// Master effect knobs
	u.selectTrack(14); settle.value; sent.clear;
	check.("names", u.shown.collect(_[0]), ["FX1 Dry/Wet", "FX1 Reverb Time", "FX1 LPF", "CONTROL FILTER", "BEAT REPEAT", "All reverb", "All delay", "All inserts"]);
	check.("positions", [0, 3, 4, 5].collect { |i| (x.norm(u.shown[i][1]) * 127).round.asInteger }, [30, 127, 0, 0]);
	down.(4); check.("touching changes nothing", sent.size, 0);
	by.(4, 0.25); check.("repeat on", [sent.asArray, mem.("master_effect/3/parameter/2"), text.value], [[[0, 106, 32]], 8, ["BEAT REPEAT", "25%"]]);
	lift.(4); 0.02.wait; check.("and back", [mem.("master_effect/3/parameter/1"), mem.("master_effect/3/parameter/2"), knobs.asArray], [0, 4, [[106, 32], [106, 0]]]);
	sent.clear; knobs.clear; down.(3); by.(3, -0.25); check.("low-pass closes from open", sent.asArray, [[0, 105, 95]]);
	lift.(3); 0.02.wait; check.("open again", [mem.("master_effect/2/parameter/2"), mem.("master_effect/2/parameter/10"), knobs.last], [90, 1, [105, 127]]);
	down.(0); down.(1); by.(0, 0.2); by.(1, 0.1); sent.clear; lift.(1); 0.02.wait;
	check.("two of one effect: the other stays", [mem.("master_effect/1/parameter/1"), sent.asArray.collect(_[1]), mem.("master_effect/1/parameter/10") > 50], [30, [102], true]);
	lift.(0); 0.02.wait; check.("then it returns too", mem.("master_effect/1/parameter/10"), 31);
	// Changed settings are read while it is held: the old ones still come back.
	0.4.wait; settle.value; down.(4); by.(4, 0.3); x.read([at.("master_effect/3/parameter/2")]); settle.value; check.("read meanwhile", x.get(at.("master_effect/3/parameter/2")), 8); lift.(4); 0.02.wait;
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
		press.(70); check.("armed", v.armed.includes(14), true);
		ticks.(12); down.(4); by.(4, 0.25); ticks.(24); lift.(4); check.("recorded", [v.length(knob), v.copyAll[knob].count { |r| r == 32 }, v.copyAll[knob].count { |r| r == -1 }], [96, 25, 71]);
		ticks.(96 - (x.ticks % 96)); seen = 96.collect { x.tick; mem.("master_effect/3/parameter/1") }; check.("repeats with the snap back", seen.sum, 25);
		down.(5); by.(5, 0.2); ticks.(5); lift.(5); check.("reverb too", v.has(m.reverb), true);
		// Stopped in the middle of it
		while { x.get(knob) < 0 } { x.tick }; sim.turn("/seqtrak/live/playing", 0); 0.05.wait; x.tick; 0.02.wait; check.("stopping ends it", [x.get(knob), mem.("master_effect/3/parameter/1")], [-1, 0]);
		sim.turn("/seqtrak/live/playing", 1); 0.05.wait;
		// They belong to a moment, also in its file.
		{
			var s = u.sections, dir = "/tmp/superglue-master-" ++ 100000.rand, y, loop = v.copyAll[knob], other;
			s.clear; s.storeAt(0, 1); v.removeTrack(14); check.("removed", [v.has(knob), x.get(knob)], [false, -1]); s.storeAt(0, 0);
			s.quantum = 6; s.selected[0] = 1; s.launch(0); while { s.waiting.notNil } { x.tick }; check.("launched", v.copyAll[knob], loop);
			s.selected[0] = 0; s.launch(0); while { s.waiting.notNil } { x.tick }; check.("another without", [v.has(knob), x.get(knob)], [false, -1]);
			other = Surface(x, apc, {}, dir); settle.value; other.sections.moments[0][1] = s.moments[0][1]; other.sections.moves[0][1] = s.moves[0][1]; other.sections.save; other.free;
			y = Sections(x, u.mover, { false }, dir); y.movements = v; y.load; check.("from the file", y.moves[0][1] !? { |a| a.keys.detect { |p| p.path == '/master/knob/5' } !? { |p| a[p] } }, loop); y.free;
			File.deleteAll(dir)
		}.value;
		press.(70)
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
	press.(71); down.(0); by.(0, 0.2); ticks.(10); lift.(0); check.("vj movement", [u.movements.has(m.vj[0]), x.get(m.vj[0]) == 64], [true, false]);
	u.movements.removeTrack(15); check.("removed: back to where it was", [x.get(m.vj[0]), visuals.last], [64, [0, 64]]);

	// Another project while a knob is held: nothing of the old one is written.
	u.selectTrack(14); down.(4); by.(4, 0.2); sim.log.clear; sim.turn("/seqtrak/live/project", 3); 0.02.wait;
	check.("forgotten", [x.get(m.knobs[4]), sim.log.count { |b| b[2] == 16 }], [-1, 0]); lift.(4);
	settle.value; 4.do { 0.55.wait; settle.value }; check.("known again", m.keep(at.("master_effect/3/type")).notNil, true)
} { |e| failed = failed + 1; e.reportError };
"% passed, % failed".format(passed, failed).postln; 0.exit }.fork(AppClock) )
