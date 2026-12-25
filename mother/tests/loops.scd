// Saved states, scenes as moments, their lengths and loops, with a simulated SEQTRAK and a simulated APC64.
(
var passed = 0, failed = 0;
var x = Seqtrak.new, sim = SeqtrakSimulator(x), apc = APC64.new, asim = APC64Simulator(apc), u, s;
var check = { |what, value, expected|
	if(value == expected) { passed = passed + 1 } { failed = failed + 1; "FAILED %: got %, expected %".format(what, value.asCompileString, expected.asCompileString).postln }
};
var settle = { 0.05.wait; while { x.pending > 0 } { 0.02.wait }; 0.05.wait };
var put = { |path, raw| var p = x.table.at("/seqtrak/" ++ path); sim.memory[p.address] = p.encode(raw) };
var is = { |path| x.get("/seqtrak/track/" ++ path) };
var text = { [asim.text[0], asim.text[1]] };
var down = { |row, column| apc.noteOn(6, 7 - row * 8 + column, 127) }, up = { |row, column| apc.noteOff(6, 7 - row * 8 + column) };
var tap = { |row, column| down.(row, column); up.(row, column) };
var turn = { |by| apc.control(0, 90, if(by < 0) { by + 128 } { by }) };
var at = { |row, column| apc.get("pad/" ++ (7 - row * 8 + column + 1) ++ "/light") };
var launch5 = { |button| apc.noteOn(0, button, 127); apc.noteOn(0, 116, 127); apc.noteOff(0, 116); apc.noteOff(0, button); 0.02.wait };
var ticks = { |n| n.do { x.tick } }, start = { sim.turn("/seqtrak/live/playing", 1); 0.05.wait; x.started };
var scene = { |patterns, mutes, length = 0| [length >> 7, length & 127] ++ patterns ++ [0] ++ mutes ++ (0 ! 8) };
{ try {
	put.("live/project", 3); put.("project/tempo", 120);
	(1..11).do { |t| put.("track/%/volume".format(t), 50 + t); put.("track/%/pan".format(t), 64); (1..6).do { |i| put.("track/%/pattern_%_step".format(t, i), [16, 32, 64, 128, 128, 20][i - 1]) } };
	// Scenes 1 to 4 and 6, and none after that. Scene 2 has its own length, and the longest pattern of scene 3 is muted.
	sim.scenes[0] = scene.(0 ! 11, 0 ! 11); sim.scenes[1] = scene.(1 ! 11, [1] ++ (0 ! 10), 48);
	sim.scenes[2] = scene.([3] ++ (1 ! 10), [1] ++ (0 ! 10)); sim.scenes[3] = scene.(5 ! 11, 0 ! 11); sim.scenes[5] = scene.(3 ! 11, 1 ! 11);
	apc.check; 0.3.wait;
	u = Surface(x, apc, { }); s = u.sections;
	settle.value; 1.2.wait; settle.value;

	// Nothing is asked by itself. Saving makes the scenes moments, two in each section, with the levels of now.
	check.("no scenes yet", [s.isEmpty, sim.log.any { |b| b[6] == 0x71 }], [true, false]);
	launch5.(77); check.("nothing saved", text.value, ["Restore", "nothing saved"]);
	launch5.(120); check.("reads", text.value, ["Save", "reading"]);
	while { u.states.busy or: { s.isEmpty } } { 0.05.wait }; 0.05.wait; check.("saved", [text.value, u.states.saves.size], [["Saved", "5 scenes"], 1]);
	("saved % settings".format(u.states.saves[0][\values].size)).postln;
	check.("two in each section", s.moments.collect { |m| m.collect(_.notNil).keep(3) }.keep(4), [[true, true, false], [true, true, false], [false, true, false], [false, false, false]]);
	check.("patterns and mutes", [s.moments[0][1].keep(11), s.moments[0][1][11..21]], [1 ! 11, [125] ++ (0 ! 10)]);
	check.("levels of now", s.moments[2][1][22..32], (1..11) + 50);
	check.("selected", s.selected.keep(4), [0, 0, 1, 0]);
	check.("lengths", [[0, 0], [0, 1], [1, 0], [1, 1], [2, 1]].collect { |m| s.stepsOf(*m) }, [16, 48, 32, 20, 128]);

	// Overview: a tap chooses when the pad is released, holding and turning sets the length.
	asim.pressView(1); 0.3.wait;
	down.(0, 1); 0.05.wait; check.("held: its length", [s.selected[0], text.value], [0, ["Moment 1.2", "3 bars"]]);
	turn.(1); check.("the next power of two", [s.stepsOf(0, 1), text.value[1]], [64, "4 bars"]);
	turn.(1); check.("and on", s.stepsOf(0, 1), 128); 9.do { turn.(1) }; check.("at most", text.value[1], "128 bars");
	9.do { turn.(-1) }; check.("back to automatic", [s.lengths[0][1], text.value[1]], [nil, "auto 2 bars"]);
	apc.noteOn(0, 120, 127); turn.(1); check.("Shift: single bars", text.value[1], "3 bars"); turn.(2); check.("several", text.value[1], "5 bars"); 3.do { turn.(-3) }; check.("at least one", text.value[1], "1 bar"); apc.noteOff(0, 120);
	turn.(1); 
	up.(0, 1); 0.05.wait; check.("turning didn't launch or choose", [s.selected[0], s.current, s.waiting], [0, nil, nil]);
	down.(1, 1); check.("steps", text.value, ["Moment 2.2", "auto 20 steps"]); apc.noteOn(0, 120, 127); turn.(1); check.("on to a whole bar", text.value[1], "2 bars"); turn.(-1); turn.(-1); apc.noteOff(0, 120); turn.(-1); check.("automatic again", s.lengths[1][1], nil); up.(1, 1);
	down.(5, 5); turn.(1); check.("an empty moment", [text.value[1], s.lengths[5][5]], ["empty", nil]); up.(5, 5);
	turn.(1); check.("without a pad nothing", s.stepsOf(0, 1), 32);
	tap.(0, 1); check.("a tap chooses", [s.selected[0], text.value[1]], [1, "moment 2"]); tap.(0, 0);

	s.setLength(0, 1, 32);
	// A loop from 1.2 to 2.2, pressed the other way round: 2 bars, 2 bars, 20 steps. It begins at the next bar.
	settle.value; start.value; ticks.(10); settle.value;
	down.(1, 1); down.(0, 1); check.("loop", [text.value, s.waiting[\moment]], [["Loop 1.2-2.2", "3 moments"], 1]);
	check.("its pads are lit", [at.(0, 0), at.(0, 1), at.(1, 0), at.(1, 1), at.(2, 1)], [[3, \dim25], [3, \blink8], [3, \full], [3, \full], [3, \dim25]]);
	up.(0, 1); up.(1, 1); check.("releasing them chooses nothing", s.waiting[\moment], 1);
	ticks.(84); check.("not yet", s.current, nil); ticks.(1); check.("begins", [s.current, is.("1/pattern_select"), is.("1/mute"), s.loop], [[0, 1], 1, 125, [1, 9]]);
	check.("the rest is dim", [at.(0, 1), at.(2, 1), at.(1, 1)], [[3, \pulse4], [3, \dim25], [3, \full]]);
	// 96 + 192 = 288 is the change to 2.1. It is announced one bar before.
	check.("room for a punch-in to grow", s.untilNext, 288 - 94); 
	x.set("/seqtrak/track/5/volume", 99);
	ticks.(96); check.("not announced yet", s.waiting, nil); ticks.(3); check.("announced", [s.waiting[\section], s.waiting[\moment], at.(1, 0), text.value], [1, 0, [3, \blink8], ["Section 2", "in 4"]]);
	ticks.(91); check.("before", s.current, [0, 1]); ticks.(3); check.("next section", [s.current, s.selected[1], is.("1/pattern_select"), text.value], [[1, 0], 0, 3, ["Section 2", "moment 1"]]);
	check.("your own changes stay", is.("5/volume"), 99);
	ticks.(192); check.("third", [s.current, is.("1/pattern_select")], [[1, 1], 5]);    // from 480, 20 steps are 120 ticks
	ticks.(118); check.("still", s.current, [1, 1]); ticks.(2); check.("round again", s.current, [0, 1]);

	// A length that is changed while it plays keeps the beat.
	// It plays from 600. With one bar it ends at the next whole bar after that.
	s.setLength(0, 1, 16); ticks.(20); check.("shorter", s.waiting !? { s.waiting[\at] }, 696); s.setLength(0, 1, nil); ticks.(80); check.("changes", s.current, [1, 0]);

	// Holding on: a tap on the one that plays ends the loop there.
	tap.(1, 0); check.("stays", [s.loop, s.waiting, s.current], [nil, nil, [1, 0]]); ticks.(400); check.("for good", s.current, [1, 0]);

	// A launch by hand ends the loop when it lands. Cancelled, the loop goes on.
	x.started; ticks.(10); down.(0, 0); down.(0, 1); up.(0, 0); up.(0, 1); ticks.(90); check.("another loop", [s.current, s.loop], [[0, 0], [0, 1]]);
	apc.noteOn(0, 114, 127); apc.noteOff(0, 114); check.("launched", s.waiting[\section], 2); check.("loop still there", s.loop, [0, 1]);
	apc.noteOn(0, 114, 127); apc.noteOff(0, 114); ticks.(95); check.("cancelled: goes on", s.current, [0, 1]);
	apc.noteOn(0, 114, 127); apc.noteOff(0, 114); ticks.(100); check.("landed: over", [s.current, s.loop], [[2, 1], nil]);

	// Stopping and starting: the moment that plays starts again, and the loop stays.
	down.(0, 0); down.(0, 1); up.(0, 0); up.(0, 1); ticks.(100); check.("loops", s.loop, [0, 1]);
	tap.(0, 5); s.setLength(0, 0, 32); sim.turn("/seqtrak/live/playing", 0); 0.05.wait; ticks.(300); check.("stopped: nothing moves", [s.current, s.waiting], [[0, 0], nil]);
	x.started; ticks.(3); sim.turn("/seqtrak/live/playing", 1); 0.05.wait; ticks.(180); check.("a whole length from the start", s.current, [0, 0]); ticks.(12); check.("then the next", s.current, [0, 1]);

	// Stored inside the loop: joins it. Emptied: left out.
	apc.noteOn(0, 73, 127); tap.(0, 0); apc.noteOff(0, 73); ticks.(500); check.("one is left: it stays", [s.current, s.waiting], [[0, 1], nil]);
	apc.noteOn(0, 77, 127); apc.noteOff(0, 77); check.("undone with its length", s.lengths[0][0], 32); ticks.(400); check.("both again", s.current[0], 0);
	down.(5, 5); down.(6, 5); check.("nothing to loop", text.value[1], "nothing to do"); up.(5, 5); up.(6, 5);

	// Restoring: a mess in the mixer, in effects, with a movement, a held punch-in and the master bypassed.
	{
		var mem = { |path| var p = x.table.at("/seqtrak/" ++ path); p.decode(sim.memory[p.address]) }, before, list, done = { while { u.states.busy } { 0.05.wait }; 0.05.wait }, type, param, other;
		sim.turn("/seqtrak/live/playing", 0); settle.value; 0.4.wait; settle.value;
		launch5.(120); done.value; check.("saved again", [text.value[0], u.states.saves.size], ["Saved", 2]);
		check.("only once", s.lengths[0][0], 32);    // the moments stayed
		before = sim.memory.deepCopy; type = x.table.at("/seqtrak/track/8/sound/insertion_a/type"); param = x.table.at("/seqtrak/master_effect/2/parameter/3");
		[["track/1/volume", 3], ["track/4/mute", 125], ["track/2/pattern_select", 5], ["track/3/sound/filter_cutoff_frequency", 7], ["project/tempo", 200], ["reverb/return", 5]].do { |c| x.set("/seqtrak/" ++ c[0], c[1]) };
		x.set(type, x.table.slotTypes[\single].first); u.master.bypass(true); settle.value; 0.5.wait; settle.value;
		// Changed without telling: only found by asking again.
		put.("track/6/pan", 9);
		u.movements.replace(IdentityDictionary[x.table.at("/seqtrak/track/9/pan") -> (5 ! 96)]); settle.value;
		apc.noteOn(0, 77, 127); apc.noteOn(0, 116, 127); apc.noteOff(0, 116); apc.noteOff(0, 77); check.("works", text.value, ["Restore", "working"]);
		done.value; settle.value; 0.4.wait; settle.value;
		list = before.keys.select { |a| before[a] != sim.memory[a] }.collect { |a| x.table.atAddress(a) !? { |p| p.path } }; check.("everything as before", list.asArray, []);
		check.("told", [text.value[0], text.value[1].endsWith("changed")], ["Restored", true]);
		check.("nothing on top", [u.master.bypassed, u.movements.has(x.table.at("/seqtrak/track/9/pan")), s.current], [false, false, nil]);
		// Again: the one before
		x.set("/seqtrak/track/1/volume", 88); settle.value; 0.4.wait; settle.value; launch5.(120); done.value; check.("two are kept", u.states.saves.size, 2);
		launch5.(77); done.value; check.("nothing changed since: the one before", mem.("track/1/volume"), 51);
		launch5.(77); done.value; check.("and the last again", mem.("track/1/volume"), 88);
		// Another sound on a track keeps its settings.
		other = x.table.at("/seqtrak/track/5/sound/name"); sim.memory[other.address] = other.encode("Other"); put.("track/5/sound/filter_cutoff_frequency", 33); x.set("/seqtrak/track/5/volume", 4);
		x.program(4); 0.3.wait; settle.value; launch5.(77); done.value; check.("another sound", [mem.("track/5/sound/filter_cutoff_frequency"), mem.("track/5/volume")], [33, 55]);
		// In Overview, Undo + Launch 5 leaves the moments alone, and Undo alone acts on release.
		apc.noteOn(0, 73, 127); tap.(0, 0); apc.noteOff(0, 73); launch5.(77); done.value; check.("moments stay", s.isFilled(0, 0), false);
		apc.noteOn(0, 77, 127); check.("not yet", s.isFilled(0, 0), false); apc.noteOff(0, 77); check.("undone", s.isFilled(0, 0), true)
	}.value;

	// Another project has its own moments and states.
	sim.log.clear; sim.turn("/seqtrak/live/project", 4); settle.value; 1.wait; settle.value;
	check.("empty", [s.loop, s.isEmpty, u.states.saves.size, sim.log.any { |b| b[6] == 0x71 }], [nil, true, 0, false]);
	sim.turn("/seqtrak/live/project", 3); settle.value; 0.5.wait; check.("and back", [s.isFilled(0, 0), u.states.saves.size], [true, 2])
} { |e| failed = failed + 1; e.reportError };
"% passed, % failed".format(passed, failed).postln; 0.exit }.fork(AppClock) )
