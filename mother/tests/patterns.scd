// Quantize, panic, and clearing, undoing and doubling patterns, with a simulated SEQTRAK and a simulated APC64.
(
var passed = 0, failed = 0, played = List.new;
var x = Seqtrak.new, sim = SeqtrakSimulator(x), osc = SeqtrakOSC(x), apc = APC64.new, asim = APC64Simulator(apc), u;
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
	put.("/seqtrak/project/tempo", 0);

	// Quantize: hold and turn. It is a setting of the SEQTRAK for all projects.
	press.(75); check.("quantize shows", text.value, ["Rec quantize", "off"]);
	apc.noteOn(0, 75, 127); 3.do { apc.control(0, 90, 1) }; apc.noteOff(0, 75); 0.05.wait;
	check.("quantize 1/16", [text.value[1], light.("button/quantize"), x.get("/seqtrak/project/tempo")], ["1/16", [1, \full], 120].put(2, x.get("/seqtrak/project/tempo")));
	settle.value; 0.4.wait; check.("SEQTRAK quantizes", sim.memory[x.table.at("/seqtrak/system/record_quantize_value").address], [3]);

	// Panic: Shift and the last Launch button.
	{
		var stopped = 0; u.silence = { stopped = stopped + 1 };
		sim.turn("/seqtrak/live/playing", 1); 0.05.wait; apc.noteOn(0, 120, 127); press.(119); apc.noteOff(0, 120); 0.05.wait;
		check.("panic", [stopped, x.get("/seqtrak/live/playing"), text.value[0]], [1, 0, "Panic"]);
		press.(119); check.("only with Shift", stopped, 1)
	}.value;

	// The visualizer hears of punch-ins: when one begins, when it is let go, and when a launch or an unplugged APC64 ends it.
	{
		var told = List.new; u.onPunch = { |n, on| told.add([n, on]) };
		press.(111); apc.noteOn(0, 64, 127); check.("punch-in begins", told.asArray, [[0, true]]); u.selectPage(1);
		apc.noteOff(0, 64); check.("and ends, also from the other page", told.asArray, [[0, true], [0, false]]); told.clear;
		press.(64); check.("no such filter there: silent", told.size, 0); u.selectPage(0); settle.value;
		apc.noteOn(0, 64, 127); u.endPunches; apc.noteOff(0, 64); check.("a launch ends it once", told.asArray, [[0, true], [0, false]]); told.clear;
		apc.noteOn(0, 64, 127); u.letGo; check.("unplugged", told.asArray, [[0, true], [0, false]]); told.clear;
		press.(65); check.("every button", told.asArray, [[1, true], [1, false]]); u.onPunch = nil; press.(109)
	}.value;

	// Patterns: clear, undo, redo, double.
	{
		var p = u.patterns, pad = { |row, column| press.(7 - row * 8 + column, 6); while { p.busy.notNil } { 0.01.wait }; 0.03.wait };
		var with = { |buttons, f| buttons.do { |b| apc.noteOn(0, b, 127) }; f.value; buttons.do { |b| apc.noteOff(0, b) } };
		var is = { |t, slot| sim.patterns[t - 1][slot] }, len = { |t, slot, steps| if(steps.notNil) { put.("/seqtrak/track/%/pattern_%_step".format(t, slot + 1), steps) }; x.table.at("/seqtrak/track/%/pattern_%_step".format(t, slot + 1)).decode(sim.memory[sim.length([t - 1, slot])]) };
		var ticker, a, b, c, sel = { |t| sim.memory[x.table.at("/seqtrak/track/%/pattern_select".format(t)).address][0] };
		asim.pressView(0); 0.3.wait; u.selectPage(0); x.set("/seqtrak/track/1/pattern_select", 0); settle.value; 0.4.wait; settle.value;
		a = is.(1, 0); a[0] = [60, 100, 0, 60, 0, 120, 0]; a[5] = [60, 80, 2, 70, 1, 3, 4]; len.(1, 0, 16); a = a.deepCopy;
		b = is.(1, 1); b[3] = [60, 90, 0, 60, 0, 60, 0]; len.(1, 1, 32); b = b.deepCopy;
		sim.log.clear; pad.(6, 0); pad.(7, 0); settle.value; check.("lowest rows alone do nothing", sim.log.count { |b| b[2] == 16 }, 0);
		check.("nothing to undo", [light.("pad/9")[0], light.("button/undo")[0], light.("button/clear")[0]], [0, 0, 1]);
		with.([73], { pad.(0, 0) }); check.("cleared", [is.(1, 0).size, text.value, p.lost(1).size], [0, ["KICK", "P1 cleared"], 1]);
		check.("shown below", [light.("pad/9"), light.("pad/1")[0], light.("button/undo")], [[9, \dim10], 0, [1, \dim10]]);
		sim.log.clear; pad.(6, 0); check.("still nothing alone", sim.log.count { |b| b[2] == 16 }, 0);
		with.([73], { pad.(0, 0) }); check.("empty isn't kept", [text.value[1], p.lost(1).size], ["empty", 1]);
		with.([77], { check.("bright while Undo is held", light.("pad/9"), [9, \full]); pad.(6, 0) });
		check.("back with all details", [is.(1, 0), len.(1, 0), p.lost(1).size, text.value[1]], [a, 16, 0, "P1 is back"]);
		// Another pattern while stopped, and the selection stays
		with.([73], { pad.(1, 0) }); check.("another one", [is.(1, 1).size, is.(1, 0), sel.(1)], [0, a, 0]);
		with.([73], { pad.(0, 0) }); check.("two levels", p.lost(1).collect(_[\slot]), [0, 1]);
		c = is.(1, 0); c[7] = [60, 50, 0, 60, 0, 30, 0]; c = c.deepCopy;
		with.([77], { pad.(6, 0) }); check.("what was there goes up", [is.(1, 0), p.lost(1).collect(_[\slot]), p.lost(1)[0][\events].size], [a, [0, 1], 1]);
		with.([120, 77], { pad.(3, 0) }); check.("redo elsewhere", [is.(1, 3), len.(1, 3), p.lost(1).size, sel.(1)], [b, 32, 1, 0]);
		with.([120, 77], { pad.(4, 0) }); check.("second level empty: a copy", [is.(1, 4), len.(1, 4), text.value[1]], [a, 16, "copy in P5"]);
		with.([120, 77], { pad.(6, 0) }); check.("redo needs one of the six", p.lost(1).size, 1);
		with.([77], { pad.(7, 0) }); check.("nothing in the second", text.value[1], "nothing there");
		// Double
		with.([120, 74], { pad.(0, 0) }); check.("doubled", [is.(1, 0).keys.asArray.sort, is.(1, 0)[21], len.(1, 0), text.value[1]], [[0, 5, 16, 21], a[5], 32, "P1 doubled"]);
		with.([77], { pad.(6, 0) }); check.("double undone", [is.(1, 0), len.(1, 0)], [a, 16]);
		len.(1, 0, 96); with.([120, 74], { pad.(0, 0) }); check.("capped at 8 bars", [len.(1, 0), is.(1, 0).keys.asArray.sort], [128, [0, 5, 96, 101]]);
		with.([120, 74], { pad.(0, 0) }); check.("no longer", text.value[1], "is 8 bars");
		// While playing: another pattern is reached between two steps, the one that plays stays.
		put.("/seqtrak/project/tempo", 128); sim.turn("/seqtrak/project/tempo", 128); sim.turn("/seqtrak/live/playing", 1); 0.05.wait;
		ticker = { x.started; loop { x.tick; (60 / 128 / 24).wait } }.fork(SystemClock);
		is.(1, 0).clear; is.(1, 0).putAll((0: [60, 100, 0, 60, 0, 120, 0], 9: [60, 70, 1, 62, 0, 90, 2])); len.(1, 0, 32); b = is.(1, 0).deepCopy; a = is.(1, 3).deepCopy;
		with.([73], { pad.(3, 0) }); check.("cleared while another one plays", [is.(1, 3).size, is.(1, 0), len.(1, 0), sel.(1), text.value[1]], [0, b, 32, 0, "P4 cleared"]);
		with.([77], { pad.(6, 0) }); check.("and brought back", [is.(1, 3), len.(1, 3), is.(1, 0), len.(1, 0), text.value[1]], [a, 32, b, 32, "P4 is back"]);
		with.([120, 74], { pad.(3, 0) }); check.("doubled while another one plays", [len.(1, 3), is.(1, 3).size, is.(1, 0)], [64, a.size * 2, b]);
		while { p.lost(1).size > 1 } { p.setLost(1, p.lost(1).keep(1)) };
		with.([120, 77], { pad.(5, 0) }); check.("copy while it plays", is.(1, 5), b);
		with.([73], { pad.(0, 0) }); check.("the one that plays", is.(1, 0).size, 0);
		ticker.stop; with.([73], { pad.(3, 0) }); check.("no clock: nothing happens", [is.(1, 3).size, text.value[1]], [a.size * 2, "not changed"]);
		x.set("/seqtrak/track/1/mute", 125); with.([73], { pad.(3, 0) }); check.("a muted track", [is.(1, 3).size, sel.(1)], [0, 0]);
		x.set("/seqtrak/track/1/mute", 0); sim.turn("/seqtrak/live/playing", 0);
		// Notes of a synth
		u.selectPage(1); x.set("/seqtrak/track/8/pattern_select", 0); settle.value; 0.4.wait; settle.value; len.(8, 0, 16);
		40.do { |i| is.(8, 0).add([i * 45 >> 7, i * 45 & 127, 0, 60 + (i % 5), 90, 0, 1, 20]) }; a = is.(8, 0).deepCopy;
		with.([120, 74], { pad.(0, 0) }); check.("synth doubled", [is.(8, 0).size, is.(8, 0)[40], len.(8, 0)], [80, [15, 0, 0, 60, 90, 0, 1, 20], 32]);
		with.([77], { pad.(6, 0) }); check.("synth undone", [is.(8, 0).asArray, len.(8, 0)], [a.asArray, 16]);
		// No answer: nothing is changed.
		c = p.lost(8).size; sim.silent = true; with.([73], { pad.(0, 0) }); sim.silent = false; check.("silent SEQTRAK", [is.(8, 0).size, p.lost(8).size, text.value[1]], [40, c, "not changed"]);
		u.selectPage(0); settle.value
	}.value;
} { |e| failed = failed + 1; e.reportError };
"% passed, % failed".format(passed, failed).postln; failed.min(1).exit }.fork(AppClock);
)
