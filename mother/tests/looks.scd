// The six looks on the pads of the VJ channel and its mute, with a simulated SEQTRAK and a simulated APC64.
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


	settle.value;
	{
		var k = u.looks, pads = List.new, all = List.new, vj = { m.vj.collect { |p| x.get(p) } };
		var lights = { (1..8).collect { |r| light.("pad/" ++ (8 - r * 8 + 8)) } }, row = { light.("track_control/8") };
		var pad = { |slot| press.(7 - slot * 8 + 7, 6) }, mute = { press.(71) };
		var fits = { |i| Looks.table[i][2].every { |r, c| var v = x.get(m.vj[c]); if(r[0].isArray) { r[0].includes(v) } { v.inclusivelyBetween(r[0], r[1]) } } };
		var old = m.onVJ;
		k.onPad = { |n| pads.add(n); all.add(n) }; k.onStrip = { |i, v| visuals.add([i, v]); all.add([i, v]) };
		check.("the table", Looks.table.every { |l| l[1].every { |p| p.inclusivelyBetween(0, 31) } and: { l[1].asSet.size == l[1].size } and: { l[2].size == 8 } and: { l[2].flat.every { |v| v.inclusivelyBetween(0, 127) } and: { l[2][7].maxItem < 126 } } }, true);
		check.("six", Looks.table.collect(_[0]), ["Sparse", "Main", "Variation", "Odd length", "Dense", "Fill"]);
		pad.(0); check.("nothing on the drum page", [pads.size, k.current], [0, nil]);
		u.selectPage(1); settle.value; m.onVJ = { |i, v| visuals.add([i, v]); all.add([i, v]) };
		check.("dim before", [lights.value.keep(6), lights.value.drop(6).collect(_[0])], [[17, \dim10] ! 6, [0, 0]]);
		6.do { |i|
			pads.clear; visuals.clear; all.clear; pad.(i);
			check.("look %".format(i + 1), [k.current, pads.asArray, fits.(i)], [i, Looks.table[i][1], true]);
			check.("off first %".format(i + 1), all[0], [7, 127]);
			check.("open again %".format(i + 1), all[1][0] == 7 and: { all[1][1] < 126 }, true);
			check.("every control once %".format(i + 1), visuals.asArray.drop(2).collect(_[0]).sort, (0..7));
			check.("the last ones count %".format(i + 1), 8.collect { |c| visuals.reverse.detect { |v| v[0] == c }[1] }, vj.value);
			check.("bright %".format(i + 1), (0..5).select { |r| lights.value[r][1] == \full }, [i])
		};
		check.("its name", text.value[0..1], ["VJ ", "Fill"]);
		{ var seen = Set.new; 12.do { pad.(1); seen.add(vj.value) }; check.("new values at every press", seen.size > 8, true) }.value;
		check.("stays the same look", [k.current, pads.size], [1, 4 + (12 * 3)]);
		pads.clear; pad.(6); pad.(7); check.("the lowest rows do nothing", [pads.size, k.current], [0, 1]);
		// Mute
		check.("lit", row.value[1], \full); x.set(m.vj[7], 40); visuals.clear; pads.clear; mute.value;
		check.("all pads off, and the Shutter back", [visuals.asArray, pads.size, k.current, x.get(m.vj[7])], [[[7, 127], [7, 40]], 0, nil, 40]);
		check.("dim", [row.value[1], (0..5).select { |r| lights.value[r][1] == \full }], [\dim10, []]); check.("says so", text.value, ["VJ ", "all pads off"]);
		visuals.clear; mute.value; check.("again, for pads of Custom mode", visuals.asArray, [[7, 127], [7, 40]]);
		x.set(m.vj[7], 127); visuals.clear; mute.value; check.("black stays black", visuals.asArray.last, [7, 127]);
		press.(110); visuals.clear; mute.value; check.("nothing in the Solo row", visuals.size, 0); press.(109);
		// Restarted visuals get the look again, with the same values
		pad.(4); { var before = vj.value; u.meter.level = 5; 1.4.wait; pads.clear; u.meter.level = 5; check.("again after a restart", [pads.asArray, k.current, vj.value == before], [Looks.table[4][1], 4, true]) }.value;
		// Not in the way of the moments, nor in Overview
		pads.clear; apc.noteOn(0, 112, 127); pad.(0); check.("moments while Launch is held", pads.size, 0); apc.noteOff(0, 112);
		asim.pressView(1); 0.05.wait; pad.(2); check.("not in Overview", pads.size, 0); asim.pressView(0); 0.05.wait
	}.value;

} { |e| failed = failed + 1; e.reportError };
"% passed, % failed".format(passed, failed).postln; 0.exit }.fork(AppClock) )
