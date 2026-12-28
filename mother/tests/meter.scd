// The level of the whole mix on the pads, with a simulated SEQTRAK and a simulated APC64.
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
	// The meter: the master's column, the sixth of the synth page, from the bottom to the top
	{
		var g = u.meter, pads = { 8.collect { |row| light.("pad/" ++ (row * 8 + 6)) } }, colors = { pads.value.collect(_[0]) }, off = 0 ! 8, dark = { |c, n| (c ! n) ++ (0 ! (8 - n)) }, bands = { |a| a.do { |v, i| g.band(i, v) } };
		u.selectPage(1); settle.value; check.("dark without the visualizer", colors.value, off);
		visuals.clear; by.(0, 0); g.level = 0; check.("silence", [g.alive, colors.value], [true, off]);
		g.level = 1; check.("one pad", colors.value, dark.(21, 1)); g.level = 63; check.("four", colors.value, dark.(21, 4)); g.level = 126; check.("all, without bands", colors.value, [21, 21, 21, 21, 21, 13, 13, 9]);
		bands.([50, 50, 50]); g.level = 90; check.("thirds", colors.value, [9, 9, 21, 21, 37, 37, 0, 0]);
		bands.([100, 0, 0]); g.level = 126; check.("only bass", colors.value, 9 ! 8); bands.([0, 40, 40]); g.level = 64; check.("no bass", colors.value, [21, 21, 37, 37, 37, 0, 0, 0]);
		bands.([0, 0, 0]); g.level = 17; check.("silent bands", colors.value, dark.(21, 2));
		g.level = 127; check.("clips", pads.value[7], [3, \blink8]); g.level = 20; check.("for a moment", pads.value[7], [3, \blink8]); 0.3.wait; g.level = 20; 0.55.wait; check.("then not", colors.value, dark.(21, 2));
		// Only there: not on the other page or in the other views
		u.selectPage(0); settle.value; g.level = 126; check.("not on the drum page", light.("pad/63")[0], 37); u.selectPage(1); check.("back at once", colors.value.includes(0), false);
		asim.pressView(1); 0.05.wait; g.level = 126; check.("not in Overview", pads.value.every { |l| #[21, 13, 9].includes(l[0]).not or: { l[1] != \full } }, true);
		asim.pressView(0); 0.05.wait; g.level = 100; check.("back in Session view", colors.value, [21, 21, 21, 21, 21, 13, 13, 0]);
		apc.noteOn(0, 112, 127); g.level = 100; check.("while Launch is held", colors.value, [21, 21, 21, 21, 21, 13, 13, 0]); apc.noteOff(0, 112);
		// It goes dark without news. When the visualizer is back, it gets the strips that were moved.
		1.4.wait; check.("dark again", [g.alive, colors.value], [false, off]);
		visuals.clear; x.set(m.vj[2], 99); x.set(m.vj[5], 12); visuals.clear; g.level = 5; check.("strips again", [visuals.asArray.includesEqual([2, 99]), visuals.asArray.includesEqual([5, 12])], [true, true]);
		visuals.clear; g.level = 6; check.("once", visuals.size, 0);
		1.4.wait
	}.value;

} { |e| failed = failed + 1; e.reportError };
"% passed, % failed".format(passed, failed).postln; failed.min(1).exit }.fork(AppClock) )
