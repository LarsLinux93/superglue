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
var save = { apc.noteOn(0, 120, 127); apc.noteOn(0, 75, 127); apc.noteOff(0, 75); apc.noteOff(0, 120); 0.02.wait };
var launch = { |n| apc.noteOn(0, 112 + n, 127); apc.noteOff(0, 112 + n) }, fixed = { |n| apc.noteOn(0, 76, 127); launch.(n); apc.noteOff(0, 76) };
var both = { |a, b| apc.noteOn(0, 112 + a, 127); apc.noteOn(0, 112 + b, 127); apc.noteOff(0, 112 + b); apc.noteOff(0, 112 + a) };
var scene1 = { apc.get("scene/1/light") }, scene2 = { apc.get("scene/2/light") };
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
	save.value; check.("reads", text.value, ["Save", "reading"]);
	while { u.states.busy or: { s.isEmpty } } { 0.05.wait }; 0.05.wait; check.("saved", [text.value, u.states.saves.size], [["Saved", "5 scenes"], 1]);
	("saved % settings".format(u.states.saves[0][\values].size)).postln;
	check.("two in each section", s.moments.collect { |m| m.collect(_.notNil).keep(3) }.keep(4), [[true, true, false], [true, true, false], [false, true, false], [false, false, false]]);
	check.("patterns and mutes", [s.moments[0][1].keep(11), s.moments[0][1][11..21]], [1 ! 11, [125] ++ (0 ! 10)]);
	check.("levels of now", s.moments[2][1][22..32], (1..11) + 50);
	check.("selected", s.selected.keep(4), [0, 0, 1, 0]);
	check.("each pair is a loop", s.loops.keep(4), [[0, 1], [0, 1], nil, nil]);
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

	// A loop from 1.2 to 1.3, pressed the other way round: 2 bars each. It is only prepared, as another section or none plays.
	s.put(0, 2, s.moments[0][0].copy.put(0, 2), nil, 32); s.setLength(0, 1, 32);
	settle.value; start.value; ticks.(10); settle.value;
	down.(0, 2); down.(0, 1); check.("loop", [text.value, s.loops[0], s.waiting], [["Section 1", "loop 2-3"], [1, 2], nil]);
	up.(0, 1); up.(0, 2); check.("releasing them chooses nothing", s.loops[0], [1, 2]);
	check.("every section shows its loop", [at.(0, 0), at.(0, 1), at.(0, 2), at.(1, 0), at.(2, 1)], [[3, \dim25], [3, \full], [3, \full], [3, \full], [3, \full]]);
	launch.(0); check.("begins with its first moment", s.waiting[\moment], 1);
	ticks.(84); check.("not yet", s.current, nil); ticks.(1); check.("plays", [s.current, is.("1/pattern_select"), is.("1/mute"), at.(0, 1)], [[0, 1], 1, 125, [3, \pulse4]]);
	// It lasts from 96 to 288. The change is announced one bar before.
	check.("room for a punch-in to grow", s.untilNext, 288 - 94);
	x.set("/seqtrak/track/5/volume", 99);
	ticks.(96); check.("not announced yet", s.waiting, nil); ticks.(3); check.("announced", [s.waiting[\moment], at.(0, 2), scene1.value, text.value], [2, [3, \blink8], [1, \full], ["Section 1", "in 4"]]);
	ticks.(92); check.("before", s.current, [0, 1]); ticks.(1); check.("next moment", [s.current, is.("1/pattern_select"), text.value[1]], [[0, 2], 2, "moment 3"]);
	check.("your own changes stay", is.("5/volume"), 99);
	ticks.(192); check.("round again", s.current, [0, 1]);
	// A length that is changed while it plays keeps the beat. It plays from 480.
	ticks.(20); s.setLength(0, 1, 16); ticks.(1); check.("shorter", s.waiting !? { s.waiting[\at] }, 576); s.setLength(0, 1, 32); ticks.(1); check.("and back", s.waiting, nil);
	// A tap on the one that plays stays there.
	tap.(0, 1); check.("stays", [s.loops[0], s.waiting, s.current], [nil, nil, [0, 1]]); ticks.(378); check.("for good", s.current, [0, 1]);
	// Now 878. A loop around what plays: it goes on, and changes at 1056.
	down.(0, 0); down.(0, 1); up.(0, 0); up.(0, 1); check.("another loop", [s.waiting, s.loops[0], text.value[1]], [nil, [0, 1], "loop 1-2"]);
	ticks.(175); check.("goes on", s.current, [0, 1]); ticks.(1); check.("and joins", s.current, [0, 0]);
	down.(0, 3); down.(1, 1); check.("two sections", text.value[1], "one section"); up.(0, 3); up.(1, 1); s.setLoop(0, 0, 1); check.("the loop is still there", [s.loops[0], s.waiting], [[0, 1], nil]);

	// Fixed + Launch waits for the end of the loop, which goes on meanwhile: 1056 + 96 + 192.
	fixed.(1); check.("at the end", [s.waiting[\section], s.waiting[\moment], s.waiting[\at], s.glides], [1, 0, 1344, false]);
	ticks.(1); check.("counts bars", text.value, ["Section 2", "in 4 bars"]);
	ticks.(95); check.("the loop goes on", [s.current, s.waiting[\section], s.waiting[\at]], [[0, 1], 1, 1344]);
	fixed.(1); check.("again cancels", [s.waiting, text.value[1]], [nil, "cancelled"]); fixed.(1); launch.(1); check.("without Fixed: earlier", s.waiting[\at], 1248); fixed.(1); check.("with it: later", s.waiting[\at], 1344);
	s.setLength(0, 1, 16); ticks.(1); check.("follows the length", s.waiting[\at], 1248); s.setLength(0, 1, 32); ticks.(1); check.("again", s.waiting[\at], 1344);
	ticks.(189); check.("last tick", s.current, [0, 1]); ticks.(1); check.("lands", [s.current, s.loops[0]], [[1, 0], [0, 1]]);

	// Holding Launch and turning: how often it plays in a sequence.
	apc.noteOn(0, 112, 127); check.("held", text.value, ["Section 1", "loop 1-2"]); turn.(1); check.("repeats", [text.value, s.repeats[0]], [["Section 1", "2x = 6 bars"], 2]); apc.noteOff(0, 112); check.("doesn't launch", s.waiting, nil);
	apc.noteOn(0, 113, 127); turn.(-1); check.("at least one", text.value[1], "1x = 52 steps"); 2.do { turn.(60) }; check.("at most", s.repeats[1], 64); 2.do { turn.(-60) }; apc.noteOff(0, 113);
	apc.noteOn(0, 119, 127); turn.(1); check.("an empty section", s.repeats[7], 1); apc.noteOff(0, 119);

	// Sections 1 and 2 in sequence, pressed the other way round. Now 1342, it begins at 1440.
	both.(1, 0); check.("sequence", [text.value, s.waiting[\section], s.sequence], [["Sections 1-2", "2 in sequence"], 0, nil]);
	ticks.(96); check.("begins", [s.current, s.sequence, scene2.value], [[0, 0], [0, 1], [1, \dim50]]);
	ticks.(288); check.("the first time over", [s.current, s.pass], [[0, 0], 1]);
	ticks.(192); check.("announced later", s.waiting !? { s.waiting[\section] }, nil); ticks.(96); check.("the second section", [s.current, s.pass], [[1, 0], 0]);
	ticks.(192); check.("its loop", s.current, [1, 1]); ticks.(119); check.("still", s.current, [1, 1]); ticks.(1); check.("the first again", [s.current, s.pass], [[0, 0], 0]);
	// A launch that is cancelled changes nothing, one that lands ends the sequence.
	launch.(2); launch.(2); check.("cancelled", [s.waiting, s.sequence], [nil, [0, 1]]); launch.(2); ticks.(72); check.("over", [s.current, s.sequence], [[2, 1], nil]); ticks.(1000); check.("a single moment stays", s.current, [2, 1]);
	// A single moment is repeated too. Now 3398: begins at 3456, section 2 takes 312 ticks, section 3 twice 96.
	s.setLength(2, 1, 16); s.setRepeats(2, 2); both.(1, 2); ticks.(56); check.("from 2 to 3", s.current, [1, 0]); ticks.(312); check.("section 3", s.current, [2, 1]);
	ticks.(191); check.("twice", s.current, [2, 1]); ticks.(1); check.("round again", s.current, [1, 0]);
	both.(5, 6); check.("nothing there", [text.value[1], s.waiting, s.sequence], ["nothing to do", nil, [1, 2]]);

	// Stopping and starting: the moment that plays starts again, and the sequence stays.
	sim.turn("/seqtrak/live/playing", 0); 0.05.wait; ticks.(300); check.("stopped: nothing moves", [s.current, s.waiting], [[1, 0], nil]);
	x.started; ticks.(3); sim.turn("/seqtrak/live/playing", 1); 0.05.wait; ticks.(187); check.("a whole length from the start", s.current, [1, 0]); ticks.(1); check.("then the next", [s.current, s.sequence], [[1, 1], [1, 2]]);

	// Emptied: left out of the loop. Brought back: joins it again.
	launch.(1); ticks.(100); check.("section 2 alone", [s.current, s.sequence], [[1, 0], nil]);
	apc.noteOn(0, 73, 127); tap.(1, 1); apc.noteOff(0, 73); ticks.(500); check.("one is left: it stays", [s.current, s.waiting], [[1, 0], nil]);
	apc.noteOn(0, 77, 127); apc.noteOff(0, 77); check.("both again", 400.collect { ticks.(1); s.current[1] }.asSet, Set[0, 1]);

	// Glides arrive together with the next moment of a loop. Track 2 goes from 52 to 20 in the last bar of 2.1, and back in the last bar of 2.2.
	s.moments[1][1][23] = 20; s.setLength(1, 1, 32); s.glides = true; launch.(1); while { s.waiting.notNil } { ticks.(1) }; ticks.(200);
	while { s.current[1] == 1 } { ticks.(1) }; check.("at its level", is.("2/volume"), 52); ticks.(94); check.("not yet", is.("2/volume"), 52); ticks.(49); check.("half way", is.("2/volume").inclusivelyBetween(33, 39), true);
	check.("stored values don't glide", s.take[23], 52);
	ticks.(47); check.("nearly there", [is.("2/volume") <= 21, s.current], [true, [1, 0]]); ticks.(2); check.("there", [is.("2/volume"), s.current], [20, [1, 1]]);
	// A finger takes over, and the change leaves it alone.
	ticks.(140); check.("on the way back", is.("2/volume") > 25, true); s.grab(x.table.at("/seqtrak/track/2/volume")); x.set("/seqtrak/track/2/volume", 77); ticks.(60); check.("yours stays", [is.("2/volume"), s.current], [77, [1, 0]]);
	// Waiting for the end, with a glide of 2 bars
	s.moments[2][1][24] = 13; s.length = 192; fixed.(2); ticks.(150); check.("glides too early", is.("3/volume"), 53); ticks.(140); check.("in the last bars", is.("3/volume").inclusivelyBetween(20, 45), true);
	fixed.(2); ticks.(99); check.("cancelled: goes back", is.("3/volume"), 53);
	s.glides = false; s.length = 96; s.setLength(0, 0, 32);

	// Restoring: a mess in the mixer, in effects, with a movement, a held punch-in and the master bypassed.
	{
		var mem = { |path| var p = x.table.at("/seqtrak/" ++ path); p.decode(sim.memory[p.address]) }, before, list, done = { while { u.states.busy } { 0.05.wait }; 0.05.wait }, type, param, other;
		sim.turn("/seqtrak/live/playing", 0); settle.value; 0.4.wait; settle.value;
		save.value; done.value; check.("saved again", [text.value[0], u.states.saves.size], ["Saved", 2]);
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
		x.set("/seqtrak/track/1/volume", 88); settle.value; 0.4.wait; settle.value; save.value; done.value; check.("two are kept", u.states.saves.size, 2);
		launch5.(77); done.value; check.("nothing changed since: the one before", mem.("track/1/volume"), 51);
		launch5.(77); done.value; check.("and the last again", mem.("track/1/volume"), 88);
		// Another sound on a track keeps its settings.
		other = x.table.at("/seqtrak/track/5/sound/name"); sim.memory[other.address] = other.encode("Other"); put.("track/5/sound/filter_cutoff_frequency", 33); x.set("/seqtrak/track/5/volume", 4);
		x.program(4); 0.3.wait; settle.value; launch5.(77); done.value; check.("another sound", [mem.("track/5/sound/filter_cutoff_frequency"), mem.("track/5/volume")], [33, 55]);
		// In Overview, Undo + Launch 5 leaves the moments alone, and Undo alone acts on release.
		apc.noteOn(0, 73, 127); tap.(0, 0); apc.noteOff(0, 73); launch5.(77); done.value; check.("moments stay", s.isFilled(0, 0), false);
		apc.noteOn(0, 77, 127); check.("not yet", s.isFilled(0, 0), false); apc.noteOff(0, 77); check.("undone", s.isFilled(0, 0), true)
	}.value;

	// Restore while a loop plays: the moment is forgotten, together with the time when it would have ended.
	{
		var beats = 0;
		sim.turn("/seqtrak/live/playing", 0); settle.value; start.value; x.tick; launch.(0); ticks.(200); check.("a loop plays", [s.current.notNil, s.runs, s.hasLoop(0)], [true, true, true]);
		s.leave; 600.do { x.tick; beats = beats + 1 }; check.("the clock goes on after it", [beats, s.current, s.upcoming], [600, nil, nil]);
		launch.(0); ticks.(200); check.("and the next launch plays again", [s.current.notNil, s.runs], [true, true]); s.cancel
	}.value;

	// Another project: all sections are gone. While it opens, the SEQTRAK doesn't answer. After that, what plays is read first.
	{
		var last = Main.elapsedTime, worst = 0, long = List.new, begun = Main.elapsedTime, beating = true, changed, answers, t0, questions = { sim.log.count { |b| b.size == 10 and: { b[2] == 0x30 } } }, all;
		sim.turn("/seqtrak/live/playing", 0); settle.value; launch.(0); check.("filled before", s.isEmpty, false);
		// The engine's controls have to go on during all of it, so nothing may block for long.
		SystemClock.sched(0, { var n = Main.elapsedTime; if(n - last > 0.05) { long.add([(last - begun).round(0.01), ((n - last) * 1000).round]) }; worst = max(worst, n - last); last = n; if(beating) { 0.002 } });  0.05.wait; worst = 0; long.clear; changed = Main.elapsedTime - begun;
		sim.log.clear; put.("track/4/mute", 125); put.("track/11/pattern_select", 5); sim.silent = true; sim.turn("/seqtrak/live/project", 4); 0.05.wait;
		check.("gone at once", [s.isEmpty, s.current, s.loops.any(_.notNil), s.repeats.maxItem, scene1.value[0]], [true, nil, false, 1, 0]);
		check.("tells that it loads", text.value, ["Project 5", "loading"]); save.value; check.("too early to save", [text.value, u.states.busy], [["Save", "wait"], false]);
		2.wait; check.("only one question at a time", questions.value < 30, true);
		sim.silent = false; answers = t0 = Main.elapsedTime; while { is.("4/mute") != 125 or: { is.("11/pattern_select") != 5 } and: { Main.elapsedTime - t0 < 5 } } { 0.005.wait }; t0 = Main.elapsedTime - t0;
		"mutes and patterns after % s, change at %, answers at %, blocked for % ms at most: %".format(t0.round(0.01), changed.round(0.01), (answers - begun).round(0.01), (worst * 1000).round, long).postln; check.("soon there", t0 < 0.5, true);
		settle.value; 1.wait; settle.value; beating = false; check.("nothing blocks for long", worst < 0.08, true); check.("scenes only when saving", [s.isEmpty, u.states.saves.size, sim.log.any { |b| b[6] == 0x71 }], [true, 0, false]);
		save.value; while { u.states.busy or: { s.isEmpty } } { 0.05.wait }; 0.05.wait; check.("its scenes", [text.value, s.loops[0], s.moments[0][0][11 + 3]], [["Saved", "5 scenes"], [0, 1], 0]);
		sim.turn("/seqtrak/live/project", 3); settle.value; 0.5.wait; settle.value; check.("back: empty too, but the saved states are there", [s.isEmpty, u.states.saves.size], [true, 2]);
		// Changed twice in a row
		sim.silent = true; sim.turn("/seqtrak/live/project", 5); 0.3.wait; sim.turn("/seqtrak/live/project", 6); 0.3.wait; sim.silent = false; 0.5.wait; settle.value; check.("the last one counts", [x.isLoading, is.("4/mute")], [false, 125])
	}.value
} { |e| failed = failed + 1; e.reportError };
"% passed, % failed".format(passed, failed).postln; failed.min(1).exit }.fork(AppClock) )
