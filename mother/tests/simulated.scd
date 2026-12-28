// The APC64's surface with a simulated SEQTRAK and a simulated APC64.
(
var passed = 0, failed = 0, played = List.new;
var x = Seqtrak.new, sim = SeqtrakSimulator(x), osc = SeqtrakOSC(x), apc = APC64.new, asim = APC64Simulator(apc), u, tapped = List.new;
var check = { |what, value, expected|
	if(value == expected) { passed = passed + 1 } { failed = failed + 1; "FAILED %: got %, expected %".format(what, value.asCompileString, expected.asCompileString).postln }
};
var settle = { 0.05.wait; while { x.pending > 0 } { 0.02.wait }; 0.05.wait };
var press = { |note, channel = 0| apc.noteOn(channel, note, 127); apc.noteOff(channel, note) };
var put = { |path, raw| var p = x.table.at(path); sim.memory[p.address] = p.encode(raw) };
var light = { |path| apc.get(path ++ "/light") };
var text = { [asim.text[0], asim.text[1]] };
var slide = { |i, from, to| apc.noteOn(0, 82 + i, 127); apc.bend(i, (from * 16383).asInteger); 5.do { |k| apc.bend(i, (from + (to - from * (k + 1) / 5) * 16383).asInteger) } };
var lift = { |i| apc.noteOff(0, 82 + i) };
{ try {
	Swipe.fine = 1; Swipe.reach = 1;    // strips move by exactly the distance, the curve has its own test: swipes.scd
	(1..11).do { |t|
		put.("/seqtrak/track/%/volume".format(t), 100); put.("/seqtrak/track/%/pan".format(t), 64);
		put.("/seqtrak/track/%/pattern_select".format(t), t % 6)
	};
	put.("/seqtrak/track/1/sound/3bandeq_mid_gain", 64); put.("/seqtrak/track/1/sound/3bandeq_low_frequency", 100);
	put.("/seqtrak/track/1/sound/insertion_b/type", x.table.effectName(0) !? { x.table.slotTypes[\single].detect { |r| x.table.effectName(r) == "LP-HP FILTER" } });
	put.("/seqtrak/track/1/sound/insertion_b/parameter/1", 256);
	put.("/seqtrak/track/1/sound/insertion_a/type", x.table.slotTypes[\single].detect { |r| x.table.effectName(r) == "SPX HALL" });
	apc.check; 0.3.wait;
	u = Surface(x, apc, { |channel, note, velocity| played.add([channel, note, velocity]) });
	settle.value;

	// Patterns: P1 at the top, 6 rows, one column per track.
	check.("kick plays pattern 2", light.("pad/49"), [9, \full]);
	check.("its other patterns", [light.("pad/57"), light.("pad/17")], [[9, \dim10], [9, \dim10]]);
	check.("free rows and column", [light.("pad/9"), light.("pad/64")], [[0, \full], [0, \full]]);
	sim.log.clear; press.(56, 6);
	check.("lit at once", [light.("pad/57"), light.("pad/49")], [[9, \full], [9, \dim10]]);
	settle.value;
	check.("pattern message", sim.log.first.asArray, [0xF0, 0x43, 0x10, 0x7F, 0x1C, 0x0C, 0x30, 0x50, 0x0F, 0, 0xF7]);
	3.wait; settle.value; sim.log.clear; press.(0, 6); press.(63, 6); settle.value; check.("free pads do nothing", sim.log.size, 0);
	0.4.wait; sim.turn("/seqtrak/track/1/pattern_select", 5); 0.1.wait;
	check.("changed on the SEQTRAK", [light.("pad/17"), light.("pad/57")], [[9, \full], [9, \dim10]]);

	// Volume strips: moving, not jumping.
	check.("volume bar", [light.("strip/1"), apc.get("strip/1/show")], [[9, \bar], [100 / 127]]);
	check.("strip 8 is for all of them", light.("strip/8"), [3, \bar]);
	apc.noteOn(0, 82, 127); apc.bend(0, 1000); check.("touching changes nothing", x.get("/seqtrak/track/1/volume"), 100);
	check.("touching shows", text.value, ["KICK volume", "100"]); lift.(0);
	slide.(0, 0.9, 0.4); check.("slides by the distance", absdif(x.get("/seqtrak/track/1/volume"), 100 - 63.5) < 2, true);
	slide.(0, 0.9, 0.1); check.("stops at the end", x.get("/seqtrak/track/1/volume"), 0);
	apc.bend(0, (0.2 * 16383).asInteger); check.("and turns round at once", absdif(x.get("/seqtrak/track/1/volume"), 12.7) < 2, true); lift.(0);
	apc.noteOn(0, 120, 127); slide.(1, 0.9, 0.4); apc.noteOff(0, 120); lift.(1);
	check.("shift is finer", absdif(x.get("/seqtrak/track/2/volume"), 100 - 12.7) < 2, true);
	settle.value; 0.4.wait; check.("device got it", sim.memory[x.table.at("/seqtrak/track/2/volume").address], [x.get("/seqtrak/track/2/volume")]);
	1.3.wait; check.("title returns", text.value, ["DRUMS", "volume"]);

	press.(122 + 0); press.(123); settle.value; check.("pan", [light.("strip/1"), apc.get("display/2")], [[9, \bipolar], ["pan"]]);
	press.(124); settle.value; check.("reverb", u.shown[0][1].path, '/seqtrak/track/1/sound/reverb_send');
	press.(124); settle.value; check.("delay", u.shown[0][1].path, '/seqtrak/track/1/sound/variation_send');

	// Channel strip: one page with filter, sends and what the SEQTRAK's three sliders move in the insert effect.
	press.(125); settle.value;
	check.("channel strip", [text.value, u.shown.collect { |s| s !? { s[0] } }], [["KICK", "Channel strip"],
		["Filter", "Resonance", "Reverb", "Delay", "Dry/Wet Balance", "Reverb Time", "LPF Cutoff Frequency", "Boost"]]);
	apc.noteOn(0, 82, 127); check.("filter open", text.value, ["Filter", "open"]); lift.(0);
	apc.noteOn(0, 87, 127); check.("real name and value", text.value, ["Reverb Time", x.text(x.table.at("/seqtrak/track/1/sound/insertion_a/parameter/1"))]); lift.(5);
	check.("Boost at 0", [light.("strip/8"), apc.get("strip/8/show")], [[9, \bar], [0.0]]);
	press.(125); settle.value; check.("only one page", apc.get("display/2"), ["Channel strip"]);
	{
		var type = "/seqtrak/track/1/sound/insertion_a/type", set = { |name| sim.turn(type, x.table.slotTypes[\single].detect { |r| x.table.effectName(r) == name }); settle.value };
		var names = { u.shown[4..6].collect { |s| s !? { s[0] } } }, at = { |n| x.table.at("/seqtrak/track/1/sound/insertion_a/parameter/" ++ n) };
		set.("VCM FLANGER"); check.("follows a new effect", names.value, ["Mix", "Speed", "Depth"]);
		set.("CLASSIC COMPRESSOR"); check.("the main one of a shared slider", names.value, ["Ratio", "Threshold", "Output Level"]);
		set.("CONTROL FILTER"); check.("filter before dry/wet", names.value[0].beginsWith("Cutoff"), true);
		set.("DAMPER RESONANCE"); check.("no strip twice", names.value, ["Dry/Wet Balance", "Damper Control", nil]);
		set.("DELAY LR"); check.("delay times together", u.shown[5][1..], [at.(1), at.(2)]);
		[1, 2].do { |n| var v = x.valueOf(at.(n)); x.set(at.(n), v.unnorm([0.3, 0.5][n - 1])) }; settle.value;
		slide.(5, 0.2, 0.4); check.("each from where it is", [1, 2].collect { |n| (x.norm(at.(n)) * 10).round.asInteger }, [5, 7]); lift.(5);
		x.table.slotTypes[\single].do { |raw|
			var name = x.table.effectName(raw), has;
			x.store(x.table.at(type), raw);
			has = (1..3).collect { |n| u.insertStrip(n) }.reject(_.isNil);
			if(name.beginsWith("No Effect") or: { name.beginsWith("Thru") }) { if(has.notEmpty) { check.(name, has.size, 0) } } {
				if(has.size < 3 and: { #["LP-HP FILTER", "DAMPER RESONANCE"].any { |n| n == name }.not }) { check.("three controls for " ++ name, has.size, 3) } }
		};
		check.("all insert effects tried", true, true);
		set.("SPX HALL")
	}.value;

	// Device, and the other page.
	press.(121); settle.value; check.("sound", u.shown.collect { |s| s !? { s[0] } }, ["Attack", "Decay", "Cutoff", "Resonance", "LFO", "LFO speed", nil, nil]);
	apc.noteOn(0, 86, 127); check.("LFO target", text.value[0].beginsWith("LFO>"), true); lift.(4);
	press.(97); settle.value;
	check.("other page", [u.track, light.("track/1"), light.("track/4"), light.("track/5")], [8, [45, \full], [57, \dim10], [29, \dim10]]);
	press.(102); settle.value; press.(121); settle.value;
	check.("DX sound", u.shown[2][0], "Mod amount");
	press.(125); settle.value; check.("DX has the same page", u.shown.keep(4).collect(_[0]), ["Filter", "Resonance", "Reverb", "Delay"]);

	// The APC64 is told whether the track plays drums or keys.
	check.("keys", apc.get("drums"), [0]);
	asim.log.clear; press.(94 + 2); check.("drums", [apc.get("drums"), asim.log.any { |b| b == [0xF0, 0x47, 0, 0x53, 0x1B, 0, 1, 1, 0xF7] }], [[1], true]);
	press.(97); press.(102); settle.value;

	// Notes go to the selected track and end where they began.
	apc.playedNote('notes', 0, 60, 99); press.(100); apc.playedNote('notes', 0, 60, 0); apc.playedNote('notes', 0, 61, 50);
	check.("notes", played.asArray, [[9, 60, 99], [9, 60, 0], [7, 61, 50]]);

	// In the drum view 16 pads play the selected drum with velocity, and never switch patterns.
	press.(96); press.(101); settle.value; asim.pressView(5); 0.3.wait; played.clear; sim.log.clear;
	check.("drum lights", [asim.pads[0], asim.pads[27], asim.pads[4], asim.pads[32], asim.pads[56]], [13, 13, 3, 0, 0]);
	apc.noteOn(6, 0, 85); apc.noteOff(6, 0); apc.noteOn(6, 40, 99); apc.noteOff(6, 40); settle.value;
	check.("drum hit", played.asArray, [[1, 60, 85], [1, 60, 0]]);
	check.("the first pad changes nothing", sim.log.size, 0);
	// One column each: shorter, reverb, delay, darker. Stronger towards the top, and back when released.
	{
		var names = #["aeg_decay_time", "reverb_send", "variation_send", "filter_cutoff_frequency"];
		var now = { names.collect { |s| sim.memory[x.table.at("/seqtrak/track/2/sound/" ++ s).address][0] } };
		var order = List.new, real = u.notes, normal = [64, 10, 40, 64];
		names.do { |s, i| x.set("/seqtrak/track/2/sound/" ++ s, normal[i]) }; settle.value; 0.4.wait; settle.value;
		u.notes = { |channel, note, velocity| order.add(now.value); real.(channel, note, velocity) };
		apc.noteOn(6, 25, 85); check.("reverb before the note", order.last, [64, 69, 40, 64]);
		0.4.wait; check.("while held", now.value, [64, 69, 40, 64]);
		apc.noteOff(6, 25); 0.05.wait; check.("back to normal", now.value, normal);
		4.do { |column|
			var steps = 4.collect { |row| var n = row * 8 + column; apc.noteOn(6, n, 85); apc.noteOff(6, n); order.last };
			check.("only column %".format(column + 1), steps.every { |v| v.every { |w, i| i == column or: { w == normal[i] } } }, true);
			steps = steps.collect(_[column]) - normal[column];
			check.("stronger upwards", [steps.abs.differentiate.drop(1).every(_ > 0), steps.last.sign], [true, #[-1, 1, 1, -1][column]])
		};
		0.1.wait; check.("a short tap can be heard", now.value[3] < 64, true);
		apc.noteOn(6, 0, 85); check.("next hit normal at once", order.last, normal); apc.noteOff(6, 0); 0.4.wait; check.("normal", now.value, normal);
		apc.noteOn(6, 25, 85); { |q| x.forget(q); x.read(q) }.(u.padParams(2)); 0.5.wait; settle.value; apc.noteOff(6, 25); 0.1.wait;
		check.("reading it back isn't a new value", now.value, normal);
		apc.noteOn(6, 25, 85); 0.5.wait; settle.value; sim.turn("/seqtrak/track/2/sound/reverb_send", 60); 0.1.wait;
		apc.noteOff(6, 25); 0.1.wait; check.("a new normal value from the SEQTRAK", now.value, [64, 60, 40, 64]);
		apc.noteOn(6, 25, 85); press.(102); 0.4.wait; apc.noteOff(6, 25); 0.1.wait; check.("another track selected meanwhile", now.value, [64, 60, 40, 64]);
		press.(101); u.notes = real; settle.value; 0.4.wait; settle.value
	}.value;
	// Note repeat, with a clock by hand.
	{
		var ticks = { |n| n.do { x.tick } }, hits = { played.select { |p| p[2] > 0 }.size }, tap = { |n| apc.noteOn(6, n, 100); apc.noteOff(6, n) };
		var starts = { |n| n.collect { var before = hits.value; x.tick; hits.value - before }.indicesOfEqual(1) };
		var send = { sim.memory[x.table.at("/seqtrak/track/2/sound/reverb_send").address][0] }, normal = send.value;
		check.("rate lights", [4, 6, 28, 30, 7].collect { |n| asim.pads[n] }, [3, 3, 3, 0, 0]);
		sim.turn("/seqtrak/live/playing", 0); 0.1.wait; played.clear;
		apc.noteOn(6, 0, 85); ticks.(48); check.("no rate, no repeat", hits.value, 1); apc.noteOff(6, 0);
		tap.(20); check.("a tap keeps the rate", [u.repeat.rate, light.("pad/21"), light.("pad/5")], [6, [3, \full], [3, \dim10]]);
		ticks.(4); played.clear; apc.noteOn(6, 0, 85); check.("stopped: counts from the hit", starts.(24), [5, 11, 17, 23]);
		check.("same velocity, on and off in turn", played.asArray, [[1, 60, 85], [1, 60, 0]].wrapExtend(8) ++ [[1, 60, 85]]);
		apc.noteOff(6, 0); check.("ends silent", played.last, [1, 60, 0]); played.clear; ticks.(24); check.("released", played.size, 0);
		// While it plays the repeats are on the beat, and never right after the first hit.
		sim.turn("/seqtrak/live/playing", 1); 0.1.wait; x.started; ticks.(5); apc.noteOn(6, 0, 70); check.("on the beat", starts.(20), [7, 13, 19]);
		apc.noteOn(6, 13, 100); check.("hold borrows", u.repeat.rate, 8); check.("triplets", starts.(24), [7, 15, 23]); 0.35.wait;
		apc.noteOff(6, 13); check.("back to the kept rate", u.repeat.rate, 6);
		x.started; check.("start in between", starts.(13), [0, 6, 12]);
		// The effect stays, and follows the pad that repeats.
		apc.noteOn(6, 25, 85); 0.4.wait; ticks.(12); check.("effect while repeating", send.value > normal, true);
		played.clear; ticks.(12); check.("one pad per drum", hits.value, 2);
		apc.noteOff(6, 25); 0.4.wait; check.("the other pad's effect", send.value, normal);
		played.clear; ticks.(12); check.("goes on", hits.value, 2); apc.noteOff(6, 0);
		tap.(20); check.("another tap turns it off", [u.repeat.rate, light.("pad/21")], [nil, [3, \dim10]]);
		// Pulled out while repeating
		tap.(28); apc.noteOn(6, 0, 85); u.letGo; played.clear; ticks.(24); check.("stops without the APC64", played.size, 0); apc.noteOff(6, 0); tap.(28);
		sim.turn("/seqtrak/live/playing", 0); 0.4.wait; settle.value
	}.value;
	apc.noteOn(6, 0, 50); asim.pressView(0); apc.noteOff(6, 0); 0.3.wait;
	check.("ends after leaving the view", played.last, [1, 60, 0]);
	check.("patterns are back", light.("pad/57")[0], 9);
	press.(97); settle.value;

	// The sampler has seven pads, one for each sample.
	press.(103); settle.value; check.("sampler has pads", apc.get("drums"), [1]);
	asim.pressView(5); 0.3.wait; played.clear;
	check.("sampler lights", [asim.pads[0], asim.pads[3], asim.pads[10], asim.pads[11], asim.pads[16]], [57, 57, 57, 0, 0]);
	[0, 3, 8, 10, 11, 16].do { |n| apc.noteOn(6, n, 70); apc.noteOff(6, n) };
	check.("sampler notes", played.asArray.select { |p| p[2] > 0 }, [60, 63, 64, 66].collect { |n| [10, n, 70] });

	// In its own views the display belongs to the APC64, except for a moment after a touch.
	check.("menus in Drum", asim.daw, false); press.(122); settle.value; check.("answers in Drum", asim.daw, true);
	1.7.wait; check.("menus in Drum again", asim.daw, false); asim.pressView(0); 0.3.wait;
	check.("our text in Session", asim.daw, true); asim.pressView(5); 0.3.wait; asim.log.clear; asim.pressView(2); 0.3.wait;
	press.(100); settle.value; sim.turn("/seqtrak/track/8/pattern_select", 3); 0.2.wait;
	check.("leaves the keys alone", asim.log.count { |b| b[0].inclusivelyBetween(0x90, 0x9F) and: { b[1] < 64 } }, 0);
	check.("colour of the root notes", [asim.log.reverse.detect { |b| b[0] == 0xB0 and: { b[1] == 0x59 } } !? { |b| b[2] }], apc.get("track/1/light").keep(1));
	press.(103); settle.value; asim.pressView(0); 0.3.wait; check.("patterns again", light.("pad/33"), [45, \full]); asim.pressView(2); 0.3.wait;
	check.("menus in Note", asim.daw, false);
	asim.log.clear; press.(100); settle.value; sim.turn("/seqtrak/track/8/volume", 77); 0.2.wait;
	check.("stays with the APC64", [asim.daw, asim.log.any { |b| b[0] == 0xF0 and: { b[4] == 0x10 } }], [false, false]);
	apc.noteOn(0, 82, 127); check.("shows a touched strip", [asim.daw, text.value], [true, ["SYNTH1 volume", "77 "]]);
	1.7.wait; check.("while touched", asim.daw, true); lift.(0);
	check.("readable for a moment", asim.daw, true); 1.7.wait; check.("menus again", asim.daw, false);
	press.(123); settle.value; check.("answers a page button", [asim.daw, text.value], [true, ["OTHER", "pan"]]);
	1.7.wait; check.("then menus", asim.daw, false);
	apc.noteOn(0, 72, 127); check.("tempo", [asim.daw, text.value[0]], [true, "Tempo"]); 1.7.wait; check.("while held", asim.daw, true);
	apc.noteOff(0, 72); 1.7.wait; check.("menus after tempo", asim.daw, false); u.taps.clear;
	asim.pressView(0); 0.3.wait; check.("title in Session", [asim.daw, text.value], [true, ["OTHER", "pan"]]);

	// Mute and solo.
	{
		var down = { |c| apc.noteOn(0, 64 + c, 127) }, up = { |c| apc.noteOff(0, 64 + c) }, tap = { |c| down.(c); up.(c); 0.05.wait; settle.value };
		var mute = { |t| sim.memory[x.table.at("/seqtrak/track/" ++ t ++ "/mute").address][0] }, solo = { sim.memory[x.table.at("/seqtrak/project/solo_track").address][0] };
		press.(96); settle.value; 0.4.wait; settle.value;
		check.("all can be heard", [light.("track_control/1"), light.("track_control/8"), light.("button/mute")], [[9, \full], [0, \full], [1, \full]]);
		tap.(1); check.("muted", [mute.(2), light.("track_control/2")], [125, [13, \dim10]]);
		down.(0); 0.4.wait; settle.value; check.("mute while held", mute.(1), 125); up.(0); 0.05.wait; settle.value; check.("back", mute.(1), 0);
		down.(1); 0.4.wait; settle.value; check.("heard while held", mute.(2), 0); up.(1); 0.05.wait; settle.value; check.("muted again", mute.(2), 125);
		tap.(1); check.("on again", mute.(2), 0);
		0.4.wait; settle.value; sim.turn("/seqtrak/track/3/mute", 125); 0.1.wait; check.("muted on the SEQTRAK", light.("track_control/3"), [17, \dim10]); sim.turn("/seqtrak/track/3/mute", 0); 0.1.wait;
		press.(110); check.("solo row", [light.("track_control/1"), light.("button/solo"), light.("button/mute")], [[9, \dim10], [1, \full], [1, \dim10]]);
		tap.(0); check.("solo", [solo.value, light.("track_control/1"), light.("button/solo")], [1, [9, \full], [1, \pulse4]]);
		tap.(3); check.("only one", [solo.value, light.("track_control/1")], [4, [9, \dim10]]);
		down.(4); 0.4.wait; down.(5); 0.4.wait; settle.value; check.("solo while held", solo.value, 6);
		up.(5); 0.05.wait; settle.value; check.("the other held one", solo.value, 5); up.(4); 0.05.wait; settle.value; check.("the solo from before", solo.value, 4);
		press.(97); settle.value; tap.(0); check.("other page", [solo.value, light.("track_control/1")], [8, [45, \full]]);
		tap.(0); check.("solo off", [solo.value, light.("button/solo")], [0, [1, \full]]);
		tap.(7); check.("the free column does nothing", [solo.value, u.master.alone], [0, false]); press.(109); 0.4.wait; settle.value
	}.value;

	// Sections. Launch buttons are notes 112 to 119, and the clock is run by hand.
	{
		var s = u.sections, down = { |n| apc.noteOn(0, n, 127) }, up = { |n| apc.noteOff(0, n) }, ticks = { |n| n.do { x.tick } };
		var set = { |path, v| x.set("/seqtrak/track/" ++ path, v) }, is = { |path| sim.memory[x.table.at("/seqtrak/track/" ++ path).address].last };
		var pads = { |row| 8.collect { |c| light.("pad/" ++ (7 - row * 8 + c + 1)) } }, now;
		press.(96); asim.pressView(0); settle.value; 0.4.wait; settle.value; while { s.take.isNil } { 0.1.wait }; sim.turn("/seqtrak/live/playing", 0); 0.1.wait;
		check.("no sections yet", (1..8).collect { |i| light.("scene/" ++ i) }.every(_ == [0, \full]), true);
		// Store two moments in section 1 and one in section 2.
		set.("1/volume", 100); set.("2/volume", 80); set.("1/pattern_select", 0); set.("2/mute", 0); settle.value;
		down.(74); press.(112); check.("stored", [s.isFilled(0, 0), text.value], [true, ["Section 1", "stored 1"]]);
		set.("1/pattern_select", 2); set.("2/volume", 40); press.(112);
		set.("1/pattern_select", 4); set.("2/mute", 125); set.("1/volume", 60); press.(113); up.(74); settle.value;
		check.("three photos", [s.isFilled(0, 1), s.isFilled(1, 0), s.isFilled(1, 1), light.("scene/1"), light.("scene/3")], [true, true, false, [1, \dim10], [0, \full]]);
		// Stopped: at once.
		press.(112); 0.05.wait; check.("launch restores the photo", [is.("1/pattern_select"), is.("1/volume"), is.("2/volume"), is.("2/mute"), light.("scene/1")], [0, 100, 80, 0, [1, \full]]);
		// Holding shows the moments in column 8, and covers no patterns.
		0.4.wait; settle.value; now = 8.collect { |i| pads.(i).keep(7) };
		down.(112); check.("moments at the side", 3.collect { |i| pads.(i)[7] }, [[3, \pulse4], [3, \dim25], [0, \full]]);
		check.("patterns stay", 8.collect { |i| pads.(i).keep(7) }, now); check.("arrows", light.("button/up"), [1, \full]);
		apc.noteOn(6, 47, 127); apc.noteOff(6, 47); check.("an empty moment", [s.selected[0], text.value[1]], [0, "empty"]);
		set.("1/volume", 90); apc.noteOn(6, 55, 127); apc.noteOff(6, 55); up.(112); 0.05.wait;
		check.("the other moment, only what differs", [is.("1/pattern_select"), is.("2/volume"), is.("1/volume")], [2, 40, 90]);
		settle.value; check.("column 8 is dark again", [8.collect { |i| pads.(i)[7][0] }.sum, light.("button/up")[0]], [0, 0]);
		down.(112); press.(95); up.(112); 0.05.wait; check.("up while held", [s.selected[0], u.page, is.("2/volume")], [0, 0, 80]);
		press.(112); 0.05.wait; check.("launch again restores all", is.("1/volume"), 100);

		// Playing: at the next bar, about 40 ms early, with a countdown.
		0.4.wait; settle.value; sim.turn("/seqtrak/live/playing", 1); sim.turn("/seqtrak/project/tempo", 120); 0.1.wait; x.started; ticks.(11);
		press.(113); ticks.(1); check.("waits", [is.("1/pattern_select"), light.("scene/2"), text.value], [0, [1, \blink8], ["Section 2", "in 4"]]);
		ticks.(61); check.("counts down", text.value, ["Section 2", "in 1"]); ticks.(20); check.("not yet", is.("1/pattern_select"), 0);
		ticks.(2); check.("lands", [is.("1/pattern_select"), is.("2/mute"), light.("scene/2"), light.("scene/1"), text.value[1]], [4, 125, [1, \full], [1, \dim10], "moment 1"]);
		press.(112); press.(112); check.("again cancels", [s.waiting, text.value[1]], [nil, "cancelled"]);
		// Shift chooses when.
		down.(120); check.("lengths on the track buttons", [light.("track/4"), light.("track/8")], [[3, \full], [3, \dim10]]); press.(102); up.(120);
		check.("two bars", [s.quantum, light.("track/1")[0]], [192, 9]); x.started; ticks.(3); press.(112); ticks.(1); check.("in bars", text.value[1], "in 2 bars"); press.(112); s.quantum = 96;

		// A glide arrives with the launch: the mixer moves before, an ending track fades out, excluded ones and patterns jump.
		x.started; ticks.(3); press.(112); ticks.(100); 0.05.wait; x.started; ticks.(3); 0.4.wait; settle.value;
		down.(76); check.("glide lengths", light.("track/4"), [3, \full]); press.(103); check.("the kick is excluded", [press.(64), light.("track_control/1")][1], [9, \dim10]); up.(76);
		check.("Fixed was only borrowed", [s.glides, light.("track_control/1"), light.("track/1")[0]], [false, [9, \full], 9]);
		press.(76); check.("tap keeps glides on", [s.glides, light.("button/fixed")], [true, [1, \full]]);
		press.(113); ticks.(46); check.("half way", [is.("1/pattern_select"), is.("1/volume"), absdif(is.("2/volume"), 40) < 5, is.("2/mute")], [0, 100, true, 0]);
		press.(113); ticks.(97); check.("cancelled: back", [is.("2/volume"), is.("2/mute"), s.current], [80, 0, [0, 0]]);
		x.started; ticks.(3); press.(113); ticks.(89); check.("faded out", [is.("2/volume") < 4, is.("2/mute"), is.("1/pattern_select")], [true, 0, 0]);
		ticks.(4); 0.05.wait; check.("lands: muted, volume kept", [is.("1/pattern_select"), is.("1/volume"), is.("2/mute"), is.("2/volume")], [4, 60, 125, 40]);
		press.(76); check.("and off", s.glides, false); s.excluded.clear;

		// A punch-in grows, isn't stored, and ends by itself with the launch.
		{
			var filter = x.table.at("/seqtrak/track/1/sound/insertion_b/parameter/1"), type = x.table.at("/seqtrak/track/1/sound/insertion_b/type"), normal, value = { x.get(filter) };
			(1..7).do { |t| x.set("/seqtrak/track/" ++ t ++ "/sound/insertion_b/type", 1711) }; settle.value; 0.4.wait; settle.value;
			(1..7).do { |t| x.set("/seqtrak/track/" ++ t ++ "/sound/insertion_b/parameter/1", 256) }; settle.value; 0.4.wait; settle.value;
			press.(111); check.("punch-in row", [light.("track_control/1"), light.("track_control/2"), light.("button/clip_stop")], [[9, \dim10], [9, \dim10], [1, \full]]);
			down.(64); ticks.(48); normal = value.value; check.("grows", normal > 256, true); ticks.(60); check.("further", value.value > normal, true);
			up.(64); 0.05.wait; check.("back to normal", value.value, 256);
			x.started; ticks.(24); press.(112); down.(64); ticks.(70); check.("at its height just before", value.value > 380, true);
			ticks.(3); check.("ends with the launch", [value.value, is.("1/pattern_select")], [256, 0]); up.(64); 0.05.wait; check.("letting go late does nothing", value.value, 256);
			press.(109)
		}.value;

		// Storing while something is held takes the normal value.
		0.4.wait; settle.value; down.(64); 0.4.wait; check.("held mute", is.("1/mute"), 125); down.(74); press.(114); up.(74); up.(64); 0.05.wait;
		check.("the photo has the normal value", [s.moments[2][0][11], is.("1/mute")], [0, 0]);
		8.do { |i| s.moments[7][i] = s.moments[0][0] }; down.(74); press.(119); up.(74); check.("full", text.value, ["Section 8", "full"]);

		// In drum view column 8 is free too, beside the rates.
		press.(100); settle.value; asim.pressView(5); 0.3.wait; now = 8.collect { |i| pads.(i).keep(7) }; down.(112);
		check.("in drum view", [light.("pad/64"), light.("pad/56"), 8.collect { |i| pads.(i).keep(7) } == now], [[3, \pulse4], [3, \dim25], true]); down.(111); up.(111); press.(109); up.(112); u.sections.launch(0); 
		// In Note view there is no column to use, only the display.
		asim.pressView(2); 0.3.wait; asim.log.clear; down.(112); check.("shown", [text.value, asim.daw], [["Section 1", "moment 1"], true]); press.(94); check.("down", s.selected[0], 1); up.(112);
		check.("keys untouched", asim.log.count { |b| b[0].inclusivelyBetween(0x90, 0x9F) and: { b[1] < 64 } }, 0);
		asim.pressView(0); 0.3.wait;

		// Overview: all moments at once.
		s.clear; sim.turn("/seqtrak/live/playing", 0); set.("1/volume", 100); set.("1/pattern_select", 1); settle.value; asim.pressView(1); 0.3.wait;
		{
			var pad = { |row, column| apc.noteOn(6, 7 - row * 8 + column, 127); apc.noteOff(6, 7 - row * 8 + column); 0.03.wait }, at = { |row, column| pads.(row)[column] };
			check.("empty", [asim.pads.sum, asim.daw], [0, true]);
			pad.(2, 0); check.("nothing there, patterns untouched", [text.value[1], is.("1/pattern_select")], ["empty", 1]);
			down.(74); pad.(2, 0); set.("1/volume", 50); pad.(2, 3); up.(74); check.("stored where pressed", [at.(2, 0), at.(2, 3), at.(2, 1), at.(3, 0), text.value], [[3, \full], [3, \dim25], [0, \full], [0, \full], ["Section 3", "stored 4"]]);
			pad.(2, 3); check.("only prepared", [s.selected[2], is.("1/volume"), at.(2, 3)], [3, 50, [3, \full]]);
			set.("1/volume", 70); press.(114); 0.05.wait; check.("launched", [is.("1/volume"), at.(2, 3)], [50, [3, \pulse4]]);
			pad.(2, 0); 0.05.wait; check.("goes there while it plays", [is.("1/volume"), at.(2, 0)], [100, [3, \pulse4]]);
			set.("1/volume", 30); down.(74); pad.(2, 0); up.(74); check.("replaced", s.moments[2][0][22], 30);
			press.(77); check.("undone", s.moments[2][0][22], 100); press.(77); check.("and back", s.moments[2][0][22], 30);
			down.(73); pad.(2, 0); up.(73); check.("cleared", [at.(2, 0), s.selected[2], text.value[1]], [[0, \full], 3, "cleared 1"]);
			press.(77); check.("clearing undone", s.moments[2][0][22], 30);
			asim.pressView(0); 0.3.wait; check.("patterns again", light.("pad/57")[0], 9)
		}.value;

		// Another project discards them
		{
			var y = Sections(x, Mover(Layers(x)), { false }); y.open(1); y.store(4); y.store(4);
			y.open(1); check.("the same project", y.isEmpty, false);
			y.open(2); check.("another project", y.isEmpty, true); y.store(0);
			y.open(1); check.("and back", y.isEmpty, true); y.free
		}.value;
		s.clear; sim.turn("/seqtrak/live/playing", 0); 0.4.wait; settle.value; press.(97); settle.value; 0.4.wait; settle.value
	}.value;

	// Transport.
	sim.log.clear; press.(91); settle.value; 0.4.wait; settle.value;
	check.("start", [sim.log.first.asArray, light.("button/play")], [[0xFA], [1, \full]]);
	press.(92); settle.value; 0.4.wait; settle.value;
	check.("record", [sim.memory[sim.live("recording")], light.("button/rec")], [[1], [1, \full]]);
	press.(92); settle.value; 0.4.wait; check.("record off, still playing", [sim.memory[sim.live("recording")], sim.memory[sim.live("playing")]], [[0], [1]]);
	press.(92); 0.1.wait; sim.log.clear; press.(93); settle.value; 0.4.wait; settle.value;
	check.("stop message", sim.log.first.asArray, [0xF0, 0x43, 0x10, 0x7F, 0x1C, 0x0C, 1, 0x10, 0x20, 0, 0xF7]);
	check.("stop ends recording", [light.("button/play"), light.("button/rec")], [[1, \dim10], [1, \dim10]]);
	press.(92); 0.2.wait; settle.value; 0.4.wait; settle.value;
	check.("record from stop", [sim.memory[sim.live("playing")], sim.memory[sim.live("recording")], light.("button/rec")], [[1], [1], [1, \full]]);
	press.(93); 0.5.wait; settle.value;
	sim.turn("/seqtrak/project/tempo", 140); 0.1.wait;
	apc.control(0, 90, 1); check.("encoder alone does nothing", x.get("/seqtrak/project/tempo"), 140);
	apc.noteOn(0, 72, 127); check.("shows tempo", text.value, ["Tempo", "140 BPM"]);
	3.do { apc.control(0, 90, 1) }; apc.control(0, 90, 127); apc.noteOff(0, 72);
	check.("hold and turn", [x.get("/seqtrak/project/tempo"), text.value[1]], [142, "142 BPM"]);
	5.do { tapped.add(Main.elapsedTime); press.(72); 0.5.wait };    // Debian's sclang waits up to 5% too long here, so compare with the real taps
	check.("tapped", absdif(x.get("/seqtrak/project/tempo"), 240 / (tapped[4] - tapped[0])) <= 1.5, true);
	settle.value; 0.4.wait; settle.value; check.("device tempo", sim.memory[x.table.at("/seqtrak/project/tempo").address], x.table.at("/seqtrak/project/tempo").encode(x.get("/seqtrak/project/tempo")));

	// A new sound on the device is read again, even without any OSC app.
	press.(121); settle.value; put.("/seqtrak/track/8/sound/aeg_decay_time", 20); x.program(7); 0.4.wait; settle.value;
	check.("new sound", x.get("/seqtrak/track/8/sound/aeg_decay_time"), 20);

	// Shortened names stay different within an effect.
	x.table.slotTypes[\single].do { |type|
		var p1 = x.table.at("/seqtrak/track/1/sound/insertion_a/parameter/1");
		var names = p1.typeParam.siblings.collect { |p| x.table.effectValue(p, type) }.reject(_.isNil).collect(_.name)
			.reject(_.isEmpty).collect { |n| u.shorten(n).keep(14) };
		if(names.size != names.collect(_.asSymbol).asSet.size) { "same name twice: % %".format(x.table.effectName(type),
			names.select { |n| names.count { |m| m == n } > 1 }).postln }
	};

	// Every page of every track: each used strip exists and has a text.
	u.selectPage(0); 11.do { |i|
		if(i == 7) { u.selectPage(1) };
		u.selectTrack(i + 1);
		[\channel, \device].do { |m|
			if(u.mode != m) { u.selectMode(m) };
			2.do { settle.value; u.shown.do { |s| s !? { if(s[1].isNil or: { x.text(s[1]).isNil } or: { x.text(s[1]).isEmpty }) { check.("track % % has a value".format(i + 1, s[0]), false, true) } } }; u.selectMode(m) }
		}
	};
	check.("all pages read", true, true);
} { |e| failed = failed + 1; e.reportError };
"% passed, % failed".format(passed, failed).postln; failed.min(1).exit }.fork(AppClock);
)
