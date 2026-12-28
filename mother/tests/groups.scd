// Strip 8 on Volume, Pan and Sends: all drums or all synths while it is touched, with a simulated SEQTRAK and APC64.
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
		var set = { |path, list, first = 1| list.do { |v, i| x.set("/seqtrak/track/%/%".format(first + i, path), v) }; settle.value };
		var now = { |path, first = 1, count = 7| count.collect { |i| x.get("/seqtrak/track/%/%".format(first + i, path)) } };
		var there = { |path, first = 1, count = 7| count.collect { |i| mem.("track/%/%".format(first + i, path)) } };
		var touch = { apc.noteOn(0, 89, 127) }, sweep = { |way, n = 20| apc.bend(7, if(way > 0) { 1 } { 16382 }); (1..n).do { |k| apc.bend(7, if(way > 0) { k * 819 } { 16383 - (k * 819) }) }; 0.05.wait };
		var to = { |part| by.(7, part); 0.05.wait }, vol = [100, 50, 80, 0, 127, 60, 90], others = [70, 110, 90, 100], log;
		set.("volume", vol); set.("volume", others, 8); set.("pan", [64, 30, 100, 64, 1, 127, 64]); set.("sound/reverb_send", [0, 20, 40, 0, 10, 0, 0]);
		check.("drums", [u.shown[7][0], light.("strip/8"), apc.get("strip/8/show")], ["DRUMS volume", [3, \bar], [1.0]]);
		// Volume: down in proportion, and back
		apc.bend(7, 9000); down.(7); check.("a touch changes nothing", now.("volume"), vol); to.(-0.3);
		{ var v = now.("volume"), f = v[4] / 127; check.("quieter", f < 0.9, true); check.("in proportion", v.every { |a, i| absdif(a, vol[i] * f) <= 1 }, true); check.("not the synths", now.("volume", 8, 4), others); check.("shown", text.value, ["DRUMS volume", (f * 100).round.asInteger.asString ++ "%"]) }.value;
		check.("the photo has the normal volume", u.sections.take.any { |v| v == vol[0] } or: { u.layers.normal(at.("track/1/volume")) == vol[0] }, true);
		to.(-0.48); lift.(7); settle.value; 0.1.wait; check.("snaps back", [now.("volume"), there.("volume"), u.layers.isHeld(at.("track/1/volume"))], [vol, vol, false]); check.("strip too", apc.get("strip/8/show"), [1.0]);
		// All the way down, and up beyond where it began: the loudest is the limit
		apc.bend(7, 16383); touch.value; sweep.(-1); check.("silent", now.("volume"), 0 ! 7); lift.(7); settle.value; check.("back from silence", there.("volume"), vol);
		vol = [100, 50, 80, 0, 90, 60, 90]; set.("volume", vol); apc.bend(7, 0); touch.value; sweep.(1); check.("louder", now.("volume"), [127, 64, 102, 0, 114, 76, 114]); lift.(7); settle.value; check.("back again", there.("volume"), vol);
		// Pan
		press.(123); settle.value; check.("pan", [u.shown[7][0], light.("strip/8")[1], apc.get("strip/8/show")], ["DRUMS pan", \bipolar, [0.5]]);
		apc.bend(7, 16383); touch.value; u.showValue(7); check.("in the middle", text.value[1], "as they are"); sweep.(-1); check.("all left", now.("pan"), 1 ! 7); check.("named", text.value, ["DRUMS pan", "100% left"]);
		lift.(7); settle.value; check.("pan back", there.("pan"), [64, 30, 100, 64, 1, 127, 64]);
		apc.bend(7, 0); touch.value; sweep.(1, 10); check.("partly right", [now.("pan")[1] > 30, now.("pan")[1] < 127, now.("pan")[5]], [true, true, 127]); lift.(7); settle.value; check.("pan back again", there.("pan"), [64, 30, 100, 64, 1, 127, 64]);
		// Sends, on both pages of the button
		press.(124); settle.value; check.("reverb", u.shown[7][0], "DRUMS reverb");
		apc.bend(7, 0); touch.value; sweep.(1); check.("all wet", now.("sound/reverb_send"), 127 ! 7); lift.(7); settle.value; check.("dry again", there.("sound/reverb_send"), [0, 20, 40, 0, 10, 0, 0]);
		press.(124); settle.value; check.("delay", u.shown[7][0], "DRUMS delay");
		u.selectPage(1); settle.value; check.("synths", u.shown[7][0], "SYNTHS delay"); apc.bend(7, 0); touch.value; sweep.(1); check.("synths and sampler, no drums", [now.("sound/variation_send", 8, 4), now.("sound/variation_send"), x.get("/seqtrak/usb_in/variation_send") == 127], [127 ! 4, 0 ! 7, false]);
		// Changing the page while it is held
		u.selectPage(0); u.selectMode(\volume); settle.value; lift.(7); settle.value; check.("still lets go", there.("sound/variation_send", 8, 4), 0 ! 4);
		// A track that changes meanwhile keeps its own change
		apc.bend(7, 9000); down.(7); to.(-0.3); 0.4.wait; settle.value; sim.turn("/seqtrak/track/2/volume", 77); 0.1.wait; lift.(7); settle.value; check.("turned meanwhile", there.("volume"), [100, 77, 80, 0, 90, 60, 90]);
		// The APC64 is unplugged, and another project
		apc.bend(7, 9000); down.(7); to.(-0.3); u.letGo; settle.value; check.("unplugged", there.("volume"), [100, 77, 80, 0, 90, 60, 90]); lift.(7);
		apc.bend(7, 9000); down.(7); to.(-0.3); sim.log.clear; sim.turn("/seqtrak/live/project", 3); 0.02.wait; lift.(7); 0.1.wait; log = sim.log.select { |b| b[2] & 16rF0 == 16r10 }; check.("another project: nothing is put back", [log.size, u.layers.isHeld(at.("track/1/volume"))], [0, false])
	}.value;

} { |e| failed = failed + 1; e.reportError };
"% passed, % failed".format(passed, failed).postln; failed.min(1).exit }.fork(AppClock) )
