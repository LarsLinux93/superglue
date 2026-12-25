// Recording movements with Rec Arm, with a simulated SEQTRAK and a simulated APC64.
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

	{
		var m = u.movements, vol = x.table.at("/seqtrak/track/1/volume"), ticks = { |n| n.do { x.tick } }, now = { x.get(vol) };
		var down = { |i| apc.noteOn(0, 82 + i, 127); apc.bend(i, 8000) }, by = { |i, part| apc.bend(i, 8000 + (part * 16383).asInteger) }, seen, list;
		sim.turn("/seqtrak/live/playing", 1); 0.05.wait; x.started; x.tick;
		// Not armed: a strip changes the normal value, as always.
		down.(0); by.(0, 0.1); lift.(0); check.("not armed", [m.has(vol), now.value, u.layers.isHeld(vol)], [false, 113, false]);
		x.set(vol, 100); press.(108); check.("row", [light.("button/rec_arm"), light.("track_control/1")], [[1, \full], [9, \dim10]]);
		press.(64); check.("armed", [light.("track_control/1"), light.("track_control/2"), light.("button/rec_arm")], [[5, \full], [13, \dim10], [1, \pulse4]]);
		// Record: ticks 0 to 47, one step down every 12.
		down.(0); check.("touching isn't moving", m.isRecording(vol), false);
		by.(0, -0.1); check.("recording", [m.isRecording(vol), light.("strip/1")[1]], [true, \redbar]);
		list = [now.value]; 3.do { |k| ticks.(12); by.(0, -0.1 * (k + 2)); list = list.add(now.value) }; ticks.(11); lift.(0);
		check.("one bar", [m.isRecording(vol), m.length(vol), light.("strip/1")[1]], [false, 96, \bar]);
		check.("the normal value stays", u.layers.normal(vol), 100);
		ticks.(49); seen = 96.collect { var v = now.value; x.tick; v };
		check.("repeats", [seen[0], seen[11], seen[12], seen[24], seen[36], seen[95]], [list[0], list[0], list[1], list[2], list[3], list[3]]);
		check.("and again", 96.collect { var v = now.value; x.tick; v }, seen);
		// The strip gets another job: the movement stays with the volume.
		press.(123); settle.value; ticks.(12); check.("strips show pan, volume goes on", [u.mode, now.value], [\pan, list[1]]);
		down.(0); by.(0, 0.2); ticks.(3); check.("pan is recorded too", m.isRecording(x.table.at("/seqtrak/track/1/pan")), true); lift.(0);
		check.("both", [m.has(x.table.at("/seqtrak/track/1/pan")), m.has(vol)], [true, true]);
		press.(122); settle.value;
		// Changing the strips while a finger is on one ends its recording, too.
		down.(0); by.(0, 0.05); press.(123); by.(0, 0.1); by.(0, 0.15); check.("moves on to pan", [m.isRecording(vol), m.isRecording(x.table.at("/seqtrak/track/1/pan"))], [false, true]); lift.(0); press.(122); settle.value;
		m.removeTrack(1); check.("removed", [now.value, x.get("/seqtrak/track/1/pan"), u.layers.isHeld(vol)], [100, 64, false]);
		// Played over: only that part changes. Longer than the loop: it grows.
		ticks.(96 - (x.ticks % 96)); down.(0); by.(0, -0.1); ticks.(95); lift.(0); list = [now.value]; ticks.(41);
		down.(0); by.(0, -0.4); ticks.(9); list = list.add(now.value); lift.(0); ticks.(96 - (x.ticks % 96));
		seen = 96.collect { var v = now.value; x.tick; v }; check.("only the part played over", [m.length(vol), seen.count { |v| v == list[1] }, seen.count { |v| v == list[0] }], [96, 10, 86]);
		down.(0); by.(0, 0.1); ticks.(100); lift.(0); check.("grows to two bars", m.length(vol), 192);
		// Not armed any more: the finger only holds, then the movement goes on. A held punch-in lies above it.
		press.(64); check.("disarmed, but it moves", light.("track_control/1"), [9, \full]);
		seen = now.value; down.(0); by.(0, -0.3); ticks.(1); list = now.value; check.("finger wins", list < (seen - 30), true); lift.(0); seen = now.value; ticks.(192);
		check.("movement goes on unchanged", [seen != list, now.value, m.length(vol)], [true, seen, 192]);
		u.layers.hold(vol, \pad, 1); ticks.(150); check.("held on top", now.value, 1); u.layers.release(vol, \pad); check.("and back", now.value == 1, false);
		// A photo holds the normal value, and launching leaves the movement.
		check.("photo", u.sections.take[22], 100);
		apc.noteOn(0, 73, 127); press.(64); apc.noteOff(0, 73); check.("Clear and the row button", [m.has(vol), now.value, text.value], [false, 100, ["KICK", "movement gone"]]);
		// Stopped: nothing is recorded. Stopping ends a recording.
		press.(64); down.(0); by.(0, -0.1); ticks.(5); sim.turn("/seqtrak/live/playing", 0); 0.05.wait; ticks.(1); check.("stop ends it", [m.isRecording(vol), m.has(vol)], [false, true]); lift.(0);
		m.removeTrack(1); down.(0); by.(0, -0.1); lift.(0); check.("stopped: the normal value", [m.has(vol), u.layers.isHeld(vol)], [false, false]);
		// A long one keeps the last 8 bars; a start in the middle.
		sim.turn("/seqtrak/live/playing", 1); 0.05.wait; down.(0); by.(0, 0.05); ticks.(900); lift.(0); check.("8 bars at most", m.length(vol), 768);
		down.(0); by.(0, 0.1); ticks.(10); x.started; ticks.(5); lift.(0); check.("start in the middle", [m.isRecording(vol), m.length(vol)], [false, 768]);
		// An effect setting
		press.(125); settle.value; down.(6); by.(6, 0.2); ticks.(20); lift.(6); check.("effect setting", m.has(x.table.at("/seqtrak/track/1/sound/insertion_b/parameter/1")), true);
		settle.value; 0.4.wait; settle.value; check.("the SEQTRAK has it", sim.memory[vol.address], [now.value]);
		// Movements belong to their moment.
		{
			var s = u.sections, store = { |n| apc.noteOn(0, 74, 127); press.(112 + n); apc.noteOff(0, 74) }, launch = { |n| press.(112 + n); while { s.waiting.notNil } { x.tick } };
			var record = { |by| x.tick; apc.noteOn(0, 82, 127); apc.bend(0, 8000); apc.bend(0, 8000 + (by * 16383).asInteger); ticks.(12); apc.noteOff(0, 82) };
			var filter = x.table.at("/seqtrak/track/1/sound/insertion_b/parameter/1"), one, two, dir = "/tmp/superglue-moves-" ++ 100000.rand, y;
			press.(122); settle.value; m.removeTrack(1); x.set(vol, 100); s.clear; s.quantum = 6;
			store.(0); launch.(0); record.(-0.2); check.("moves live", m.has(vol), true);
			launch.(0); check.("not stored: launching again clears it", [m.has(vol), now.value, s.current], [false, 100, [0, 0]]);
			record.(-0.2); one = m.copyAll[vol]; store.(0); check.("stored with the moment", [s.moves[0][1][vol], s.moves[0][0].size, s.current, m.has(vol)], [one, 0, [0, 1], true]);
			s.select(0, 0); while { s.waiting.notNil } { x.tick }; check.("the first has none", [m.has(vol), now.value], [false, 100]);
			record.(-0.5); two = m.copyAll[vol]; store.(1); check.("another section", s.moves[1][0][vol], two);
			s.select(0, 1); while { s.waiting.notNil } { x.tick }; check.("each has its own", [m.copyAll[vol], now.value], [one, one.wrapAt(x.ticks)]);
			launch.(1); check.("also between sections", m.copyAll[vol], two);
			record.(0.3); launch.(1); check.("changes that weren't stored are gone", m.copyAll[vol], two);
			m.removeTrack(1); launch.(1); check.("removed, but still stored", m.copyAll[vol], two);
			// Gliding away begins where the movement is.
			s.length = 96; one = now.value; s.launch(1, false); while { s.waiting.notNil } { x.tick }; one = now.value;
			s.selected[0] = 0; s.launch(0, true); while { s.waiting.notNil } { x.tick }; check.("glide begins at the movement", [m.has(vol), absdif(now.value, one) <= 2, one < 60], [false, true, true]);
			ticks.(97); check.("and ends at the photo", now.value, 100);
			// Overview: clear and undo take them along.
			s.remove(1, 0); check.("cleared", s.moves[1][0], nil); s.undoLast; check.("undone", s.moves[1][0][vol], two);
			// A finger that stays on the strip during a launch
			s.selected[1] = 0; down.(0); by.(0, -0.1); ticks.(3); s.launch(1, false); while { s.waiting.notNil } { x.tick }; check.("a running recording isn't taken along", m.isRecording(vol), false); lift.(0); check.("then the new moment moves", [m.copyAll[vol], now.value], [two, two.wrapAt(x.ticks)]);
			// The file, read by another one that knows no values yet
			y = Sections(x, u.mover, { true }, dir); y.movements = m; settle.value; 0.3.wait; y.moments[2][1] = s.moments[1][0]; y.moves[2][1] = IdentityDictionary[vol -> two, filter -> (300 ! 96)]; y.save; y.free;
			y = Sections(x, u.mover, { true }, dir); y.movements = m; y.load; check.("saved", [y.moves[2][1][vol], y.moves[2][1][filter], y.moments[2][1]], [two, 300 ! 96, s.moments[1][0]]);
			x.forget([filter]); m.replace(y.moves[2][1]); ticks.(1); settle.value; ticks.(2); check.("a setting nobody looked at", x.get(filter), 300); y.free;
			File.deleteAll(dir)
		}.value;
		sim.turn("/seqtrak/live/project", 2); 0.1.wait; check.("another project", [m.has(vol), u.layers.isHeld(vol)], [false, false])
	}.value;
} { |e| failed = failed + 1; e.reportError };
"% passed, % failed".format(passed, failed).postln; 0.exit }.fork(AppClock);
)
