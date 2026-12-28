// Before superglue ends, everything it holds goes back to normal. Otherwise the next start would take that for normal.
(
var passed = 0, failed = 0, played = List.new, s, before, differs, normal, stop;
var x = Seqtrak.new, sim = SeqtrakSimulator(x), osc = SeqtrakOSC(x), apc = APC64.new, asim = APC64Simulator(apc), u;
var check = { |what, value, expected|
	if(value == expected) { passed = passed + 1 } { failed = failed + 1; "FAILED %: got %, expected %".format(what, value.asCompileString, expected.asCompileString).postln }
};
var settle = { 0.05.wait; while { x.pending > 0 } { 0.02.wait }; 0.05.wait };
var press = { |note, channel = 0| apc.noteOn(channel, note, 127); apc.noteOff(channel, note) };
var put = { |path, raw| x.table.at(path) !? { |p| sim.memory[p.address] = p.encode(raw) } };
var light = { |path| apc.get(path ++ "/light") };
var text = { [asim.text[0], asim.text[1]] };
var slide = { |i, from, to| apc.noteOn(0, 82 + i, 127); apc.bend(i, (from * 16383).asInteger); 5.do { |k| apc.bend(i, (from + (to - from * (k + 1) / 5) * 16383).asInteger) } };
var lift = { |i| apc.noteOff(0, 82 + i) };
{ try {
	(1..11).do { |t| put.("/seqtrak/track/%/volume".format(t), 100); put.("/seqtrak/track/%/pan".format(t), 64); put.("/seqtrak/track/%/sound/3bandeq_mid_gain".format(t), 64); put.("/seqtrak/track/%/sound/reverb_send".format(t), 10) };
	3.do { |i| put.("/seqtrak/master_effect/%/on_off".format(i + 1), 1) }; put.("/seqtrak/project/tempo", 120); put.("/seqtrak/project/solo_track", 0);
	apc.check; 0.3.wait; u = Surface(x, apc, { }); s = u.sections; settle.value; 1.2.wait; settle.value; 3.do { 0.6.wait; settle.value };
	normal = { sim.memory.collect(_.copy) };
	differs = { sim.memory.keys.select { |a| sim.memory[a] != before[a] }.collect { |a| x.table.atAddress(a) !? { |p| p.path } ? a }.asArray };
	stop = { var done = false, start = Main.elapsedTime; u.stop { done = true }; while { done.not and: { Main.elapsedTime - start < 8 } } { 0.01.wait }; [done, Main.elapsedTime - start < 4] };
	before = normal.value;

	// Boost, both master switches, a movement on a level, a recorded knob, a held strip, a held page punch-in, Solo and a glide on its way
	x.set("/boost/1", 100); x.set("/boost/5", 127); u.master.bypass(true); u.master.solo(true); settle.value; 0.5.wait; settle.value;
	check.("they are there", differs.value.size > 8, true);
	u.layers.hold(x.table.at("/seqtrak/track/3/volume"), \movement, 20); u.layers.hold(x.table.at("/seqtrak/track/3/volume"), \finger, 90);
	u.layers.hold(u.master.reverb, \finger, 100); u.layers.hold(u.master.knobs[0], \movement, 90); 0.2.wait;
	u.selectPage(0); u.instVarPut(\row, \punch); u.rowPress(1); 50.do { x.tick }; 0.4.wait; settle.value;
	u.mover.add(x.table.at("/seqtrak/track/4/pan"), nil, 100, 20, 64); 10.do { x.tick }; settle.value; 0.4.wait; settle.value;
	check.("and more", [differs.value.any { |p| p.asString.contains("reverb_send") }, x.get("/seqtrak/track/4/pan") > 64, x.get("/seqtrak/track/3/volume")], [true, true, 90]);
	sim.log.clear; check.("it ends soon", stop.value, [true, true]);
	check.("everything is back", differs.value, []);
	("  % messages".format(sim.log.count { |b| b[2] == 16 })).postln;
	x.tick; 0.1.wait; check.("nothing goes on", differs.value, []);

	// The next one starts with the normal values.
	u = Surface(x, apc, { }); settle.value; 1.wait; settle.value; x.set("/boost/1", 127); 0.6.wait; settle.value; check.("a boost from there", differs.value.isEmpty, false);
	x.set("/boost/1", 0); 0.6.wait; settle.value; check.("and back", differs.value, []);
	// A SEQTRAK that is gone doesn't hold it up.
	u.master.bypass(true); 0.5.wait; sim.silent = true; check.("without an answer", stop.value, [true, true])
} { |e| failed = failed + 1; e.reportError };
"% passed, % failed".format(passed, failed).postln; failed.min(1).exit }.fork(AppClock) )
