// What may not happen while a pattern is edited: that the selection or the project changes under it. With a simulated SEQTRAK.
(
var passed = 0, failed = 0, played = List.new, p, s, sel, notes, fill, reset, wait, blocked = false;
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
	(1..11).do { |t| put.("/seqtrak/track/%/volume".format(t), 100); (1..6).do { |i| put.("/seqtrak/track/%/pattern_%_step".format(t, i), 64) } };
	put.("/seqtrak/project/tempo", 120); apc.check; 0.3.wait;
	u = Surface(x, apc, { }); p = u.patterns; s = u.sections; sel = x.table.at("/seqtrak/track/1/pattern_select");
	settle.value; 1.2.wait; settle.value;
	notes = { sim.patterns[0].collect(_.size) };
	fill = { 6.do { |i| sim.patterns[0][i].clear }; 64.do { |i| sim.patterns[0][0][i] = [100, 0, 0, 60, 0, 60, 0] }; sim.patterns[0][3][5] = [99, 0, 0, 60, 0, 60, 0]; sim.turn("/seqtrak/track/1/pattern_1_step", 64) };
	reset = { x.set(sel, 0); settle.value; fill.value; 0.02.wait };
	wait = { |f, limit = 6| var end = Main.elapsedTime + limit; while { f.value.not and: { Main.elapsedTime < end } } { 0.001.wait } };

	// Two moments: P1 and P4
	reset.value; s.storeAt(0, 0); x.set(sel, 3); settle.value; s.storeAt(0, 1); reset.value; s.select(0, 0); s.launch(0); settle.value;
	{
		var middle = { wait.({ sim.patterns[0][0].size > 70 }) }, end = { wait.({ p.busy.isNil }) }, result;
		// Another moment is chosen while the SEQTRAK is stopped: it waits for the end of the edit.
		p.double(1, 0, { |r| result = r }); middle.value; s.select(0, 1); check.("it waits", [x.get(sel), s.waiting.notNil], [0, true]); end.value;
		check.("the edit is complete", [result, notes.value], [\doubled, [128, 0, 0, 1, 0, 0]]);
		x.tick; settle.value; check.("then it lands", [x.get(sel), s.current, s.waiting], [3, [0, 1], nil]);
		// Something else selects another pattern: the rest isn't written there.
		reset.value; p.double(1, 0, { |r| result = r }); middle.value; x.set(sel, 3); end.value; settle.value;
		check.("another pattern stays as it is", [result, notes.value.drop(1), sim.memory[sel.address], p.lost(1)[0][\events].size], [\unequal, [0, 0, 1, 0, 0], [3], 64]);
		// On the SEQTRAK itself: superglue hears of it a little later.
		reset.value; 0.4.wait; settle.value; p.double(1, 0, { |r| result = r }); middle.value; sim.turn("/seqtrak/track/1/pattern_select", 3); end.value; settle.value;
		check.("chosen on the SEQTRAK", [result, ("  % notes too many".format(notes.value[3] - 1)).postln !? { notes.value[3] < 6 }, sim.memory[sel.address]], [\unequal, true, [3]]);
		// Another pattern than the selected one is edited: the new choice stays.
		reset.value; p.double(1, 0, { }); end.value; x.set(sel, 1); settle.value; fill.value; p.double(1, 0, { |r| result = r }); middle.value; x.set(sel, 4); end.value; settle.value;
		check.("the new choice stays", [sim.memory[sel.address], notes.value.drop(1)], [[4], [0, 0, 1, 0, 0]]);
		// While another one is selected for a moment, the SEQTRAK is asked for it, for example after a new sound.
		reset.value; 0.4.wait; settle.value; result = nil; p.clear(1, 3, { |r| result = r }); wait.({ sim.memory[sel.address] == [3] }); x.read([sel]); wait.({ x.get(sel) == 3 }, 0.5); end.value; settle.value;
		check.("only for a moment", [result, notes.value, sim.memory[sel.address], x.get(sel)], [\cleared, [64, 0, 0, 0, 0, 0], [0], 0]);
		// Another project
		reset.value; p.double(1, 0, { |r| result = r }); middle.value; sim.turn("/seqtrak/live/project", 5); wait.({ x.get("/seqtrak/live/project") == 5 }); sim.log.clear; end.value;
		check.("another project: nothing is written", [result, sim.log.count { |b| b[2] == 16 }, notes.value[0] < 128, p.lost(1).size], [\unequal, 0, true, 0]);
		0.5.wait; settle.value; sim.turn("/seqtrak/live/project", 0); 0.5.wait; settle.value; check.("the old pattern belongs to the old one", p.lost(1)[0][\events].size, 64)
	}.value;

	// A loop of two moments of 4 bars. A step that comes due during an edit lands late, and the beat stays.
	{
		var ticks = { |n| n.do { x.tick } }, result, hold = { |f| s.isBlocked = { true }; f.value; s.isBlocked = { p.busy.notNil } };
		var edit = { result = nil; u.patternPad(2, 0); [asim.text[1], p.busy.notNil] };
		reset.value; s.storeAt(0, 0); x.set(sel, 3); settle.value; s.storeAt(0, 1); reset.value; s.setLoop(0, 0, 1); s.launch(0); settle.value;
		sim.turn("/seqtrak/live/playing", 1); 0.05.wait; x.started; ticks.(10); check.("plays", [s.current, s.untilNext], [[0, 0], 375]);
		hold.({ ticks.(380); check.("not during an edit", [s.current, x.get(sel), s.untilNext < 0], [[0, 0], 0, true]) });
		ticks.(1); check.("late", [s.current, x.get(sel)], [[0, 1], 3]); check.("but on the beat", s.untilNext, 768 - 390);
		hold.({ s.launch(0, true); ticks.(385); check.("a launch at the end waits too", s.current, [0, 1]) }); ticks.(1); check.("and lands once", [s.current, s.waiting], [[0, 0], nil]);

		// An edit doesn't begin when a change is near, also if that comes by itself.
		check.("far away", s.isNear, false); ticks.(180); check.("two bars before", s.isNear, false); ticks.(8); check.("near", [s.isNear, s.waiting], [true, nil]);
		apc.noteOn(0, 73, 127); check.("refused", edit.value, ["launch waits", false]); apc.noteOff(0, 73);
		s.setLength(0, 0, 16); s.setLength(0, 1, 16); 200.do { x.tick; result = result.add(s.isNear) }; check.("a loop of single bars leaves room", result.includes(false), true);
		sim.turn("/seqtrak/live/playing", 0); 0.05.wait
	}.value;

	// Another project while a button is held: nothing of the old one is written, not at once and not when it is let go.
	{
		var writes = { sim.log.select { |b| b[2] == 16 }.collect { |b| x.table.atAddress(b[6] << 16 | (b[7] << 8) | b[8]) !? { |p| [p.path, b[9]] } ? b } }, told = List.new, bends = List.new, number = 0;
		var change = { |name, press, letGo|
			0.4.wait; settle.value; press.value; 0.3.wait; settle.value; sim.log.clear; number = number + 1;
			sim.turn("/seqtrak/live/project", number); 0.1.wait; check.(name ++ ": at the change", writes.value.asArray, []);
			1.wait; settle.value; sim.log.clear; letGo.value; 0.1.wait; check.(name ++ ": let go", writes.value.asArray, [])
		};
		var punch = { |n| [{ u.instVarPut(\row, \punch); u.rowPress(n); 100.do { x.tick } }, { u.rowRelease(n); u.instVarPut(\row, \mute) }] };
		put.("/seqtrak/track/1/sound/insertion_b/type", x.table.slotTypes[\single].detect { |r| x.table.effectName(r) == "LP-HP FILTER" }); put.("/seqtrak/track/1/sound/insertion_b/parameter/1", 256); x.reload("/seqtrak"); 1.wait; settle.value;
		s.leave; u.selectPage(0); u.instVarPut(\row, \mute); change.("mute", { u.rowPress(0) }, { u.rowRelease(0) });
		u.instVarPut(\row, \solo); change.("solo", { u.rowPress(0) }, { u.rowRelease(0) }); u.instVarPut(\row, \mute);
		u.onPunch = { |n, on| told.add([n, on]) }; u.pagePunches.onBend = { |channel, value| bends.add(value) };
		change.("filter punch-in", *punch.(0)); check.("it ended", told.asArray, [[0, true], [0, false]]);
		change.("pitch punch-in", *punch.(2)); check.("the pitch is back", bends.last, 8192);
		change.("drum pad", { u.throw(1, 0, 3) }, { u.endThrow(1); 0.3.wait });
		// The visuals belong to no project: holding their Solo still only lasts as long as it is held.
		u.selectPage(1); u.instVarPut(\row, \solo); u.rowPress(6); 0.4.wait; sim.turn("/seqtrak/live/project", 0); 0.5.wait; settle.value; u.rowRelease(6); check.("Solo of the visuals", u.looks.soloed, false);
		u.selectPage(0); u.instVarPut(\row, \mute); u.onPunch = nil
	}.value;

	// Not while a saved state is put back, but while one is saved.
	{
		var end = { wait.({ u.states.busy.not }, 15) };
		s.leave; reset.value; u.states.save({ }); check.("while saving", [u.states.busy, u.states.restoring], [true, false]); end.value;
		x.set("/seqtrak/track/3/volume", 50); settle.value; u.states.restore({ }); apc.noteOn(0, 73, 127); u.patternPad(1, 0); check.("while restoring", [asim.text[1], p.busy, notes.value[0]], ["wait", nil, 64]); apc.noteOff(0, 73);
		end.value; check.("over", u.states.restoring, false)
	}.value;

	// Another pattern of a synth, while all play: also with a new length, at a slow tempo, and not if there is no time for it.
	{
		var beating = true, list = { |slot| sim.patterns[8][slot] }, result, edit, note = { |i, n| [i * 120 >> 7, i * 120 & 127, 0, n, 50, 0, 0, 60] };
		settle.value; [64, 67].do { |n, slot| list.(slot).clear; 16.do { |i| list.(slot).add(note.(i, n)) }; sim.turn("/seqtrak/track/9/pattern_%_step".format(slot + 1), 16) }; x.set("/seqtrak/track/9/pattern_select", 0);
		sim.turn("/seqtrak/live/playing", 1); settle.value; 0.4.wait; settle.value; x.started;
		SystemClock.sched(0, { x.tick; if(beating) { 2.5 / x.get("/seqtrak/project/tempo") } });
		edit = { |what ... args| result = nil; p.perform(what, 9, *(args ++ [{ |r| result = r }])); wait.({ result.notNil }, 30); [result, list.(0).size, list.(1).size] };
		[[120, 0.1], [200, 0.1], [5, 3]].do { |a|
			x.set("/seqtrak/project/tempo", a[0]); settle.value; a[1].wait;
			check.("double at %".format(a[0]), edit.(\double, 1), [\doubled, 16, 32]); check.("and back", edit.(\restore, 0, 1), [\restored, 16, 16])
		};
		x.set("/seqtrak/project/tempo", 230); settle.value; check.("too fast for a synth", edit.(\double, 1), [\playing, 16, 16]);
		beating = false; sim.turn("/seqtrak/live/playing", 0); x.set("/seqtrak/project/tempo", 120); settle.value; 3.wait
	}.value;

	// The SEQTRAK doesn't answer. Some settings aren't there with every sound, so those say nothing.
	{
		var ask = { |path| var p = x.table.at("/seqtrak/track/1/" ++ path); asim.text[0] = ""; asim.text[1] = ""; x.forget([p]); sim.silent = true; x.read([p]); 1.4.wait; sim.silent = false; [asim.text[0], asim.text[1]] };
		settle.value; 1.6.wait; check.("a setting that can be missing", ask.("sound/3bandeq_mid_gain")[1] == "no answer", false);
		check.("one that is always there", ask.("volume"), ["SEQTRAK", "no answer"])
	}.value
} { |e| failed = failed + 1; e.reportError };
"% passed, % failed".format(passed, failed).postln; failed.min(1).exit }.fork(AppClock) )
