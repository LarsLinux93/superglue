// Boost: the strip that pushes the EQ of the drums, with a simulated SEQTRAK and a simulated APC64.
// mother/tests/run boost.scd
(
var x = Seqtrak.new, sim = SeqtrakSimulator(x), apc = APC64.new, asim = APC64Simulator(apc), u, b;
var passed = 0, failed = 0;
var check = { |name, got, want| if(got == want) { passed = passed + 1 } { failed = failed + 1; "FAILED %: got %, expected %".format(name, got.asCompileString, want.asCompileString).postln } };
var settle = { 0.05.wait; while { x.pending > 0 } { 0.02.wait }; 0.05.wait };
var press = { |note| apc.noteOn(0, note, 127); apc.noteOff(0, note) };
var bandNames = ["low_frequency", "low_gain", "mid_frequency", "mid_gain", "high_frequency", "high_gain"];
var at = { |t, name| x.table.at("/seqtrak/track/%/sound/3bandeq_%".format(t, name)) };
// The EQ as the SEQTRAK has it: low, mid and high as [frequency, gain]
var mem = { |t| bandNames.collect { |n| var p = at.(t, n); p.decode(sim.memory[p.address]) } };
var load = { |t, eq| bandNames.do { |n, i| var p = at.(t, n); sim.memory[p.address] = p.encode(eq[i]) } };
var strip = { |t, amount| x.set(b.at(t), amount); settle.value; 0.4.wait; settle.value };
var hz = { |raw| at.(1, "mid_frequency").value.text(raw).replace(",", "").asFloat.round.asInteger };
var flat = [111, 64, 141, 64, 157, 64], swipe;
{ try {
	(1..7).do { |t| load.(t, flat) };
	load.(4, [101, 48, 200, 68, 157, 64]);    // hat: rumble cut, voice raised
	load.(2, [111, 64, 130, 56, 157, 92]);    // snare: mid cut, high nearly at its limit
	load.(6, [111, 72, 141, 64, 157, 64]);    // percussion: low raised
	apc.check; 0.3.wait;
	u = Surface(x, apc, {}); b = u.boost; settle.value;

	// The strip
	press.(125); settle.value;
	check.("on strip 8", [u.shown[7][0], u.shown[7][1] === b.at(1)], ["Boost", true]);
	check.("known before it is used", x.get(at.(1, "low_gain")), 64);
	swipe = { |from, to| apc.noteOn(0, 89, 127); apc.bend(7, (from * 16383).asInteger); 20.do { |k| apc.bend(7, (from + (to - from * (k + 1) / 20) * 16383).asInteger) }; apc.noteOff(0, 89) };
	swipe.(0.02, 1); check.("shown", asim.text, ["Boost", "100%"]); settle.value; 0.4.wait; settle.value;
	check.("kick at the top", mem.(1).collect { |v, i| if(i.even) { hz.(v) } { v } }, [50, 80, 437, 56, 2481, 72]);
	swipe.(0.98, 0); settle.value; 0.4.wait; settle.value; check.("down again: the patch", [mem.(1), asim.text[1]], [flat, "0% "]);
	check.("nothing is held", bandNames.any { |n| u.layers.isHeld(at.(1, n)) }, false);
	strip.(1, 64); check.("half way", mem.(1).clump(2).flop[1], [72, 60, 68]); strip.(1, 0);
	u.selectPage(1); settle.value; check.("not on the synths", u.shown[7], nil); u.selectPage(0); settle.value;

	// What the patch does with a band decides.
	strip.(4, 127); check.("cut: left alone, raised: at its own frequency, flat: from the table", mem.(4).collect { |v, i| if(i == 4) { hz.(v) } { v } }, [101, 48, 200, 79, 7951, 75]);
	strip.(4, 0); check.("hat is back", mem.(4), [101, 48, 200, 68, 157, 64]);
	strip.(2, 127); check.("at most 12 dB", mem.(2), [111, 64, 130, 56, 157, 96]); strip.(2, 0);
	strip.(6, 127); check.("raised, without a value of its own", mem.(6).keep(2), [111, 83]); strip.(6, 0);
	check.("all others untouched", [3, 5, 7].collect(mem), flat ! 3);
	Boost.table.do { |row, i| row.do { |v, k| v !? { check.("table % %".format(i + 1, k), absdif(hz.(b.nearest(at.(i + 1, bandNames[k * 2]), v[0])) / v[0], 1) < 0.02, true) } } };

	// The frequency moves while the band is flat, on the way up and down.
	{
		var order = { sim.log.select { |m| m[2] == 16r10 }.collect { |m| x.table.atAddress(m[6] << 16 | (m[7] << 8) | m[8]) }.collect { |p| p === at.(1, "low_frequency") } };
		sim.log.clear; x.set(b.at(1), 127); check.("frequency first", order.value.indexOf(true), 0);
		settle.value; 0.4.wait; settle.value; sim.log.clear; x.set(b.at(1), 0); check.("and last", sim.log.select { |m| m[2] == 16r10 }.keep(2).collect { |m| x.table.atAddress(m[6] << 16 | (m[7] << 8) | m[8]).path }, ["low_gain", "low_frequency"].collect { |n| at.(1, n).path });
		settle.value; 0.4.wait; settle.value
	}.value;

	// Another sound while it is up: starts at 0 and isn't changed.
	{
		var new = [90, 70, 100, 60, 170, 64];
		strip.(1, 127); load.(1, new); x.program(0); 0.8.wait; settle.value;
		check.("new sound untouched", [mem.(1), x.get(b.at(1)), bandNames.collect { |n| x.get(at.(1, n)) }], [new, 0, new]);
		strip.(1, 127); check.("boosted from its own values", mem.(1).keep(4), [90, 86, 100, 60]); strip.(1, 0); check.("and back", mem.(1), new);
		// Moved right after the change: it waits for the new values.
		load.(1, flat); x.program(0); x.set(b.at(1), 127); 0.9.wait; settle.value; check.("waits for the new sound", hz.(mem.(1)[0]), 50); strip.(1, 0); check.("which is known", mem.(1), flat);
		strip.(3, 127); x.program(9); 0.5.wait; check.("another track's sound doesn't matter", x.get(b.at(3)), 127); strip.(3, 0)
	}.value;

	// Values that aren't known yet
	x.forget(b.paramsOf(5)); x.set(b.at(5), 127); settle.value; 0.4.wait; settle.value; check.("reads first", hz.(mem.(5)[2]), 3509); strip.(5, 0); check.("and back again", mem.(5), flat);

	// A knob on the SEQTRAK makes superglue read the sound again: no change.
	strip.(1, 127); x.control(0, 20, 5); 0.6.wait; settle.value; check.("stays with a knob", mem.(1)[1], 80); strip.(1, 0); check.("and the patch is known", mem.(1), flat);

	// Recorded as a movement
	u.movements.toggle(1); sim.turn("/seqtrak/live/playing", 1); 0.05.wait;
	apc.noteOn(0, 89, 127); apc.bend(7, 0); x.tick; 30.do { |k| apc.bend(7, (k * 500)); x.tick }; apc.noteOff(0, 89);
	check.("movement", u.movements.has(b.at(1)), true);
	{ var seen = 96.collect { x.tick; x.get(at.(1, "low_gain")) }.asSet; check.("moves the EQ", seen.size > 5, true) }.value;
	u.movements.removeTrack(1); u.movements.toggle(1); sim.turn("/seqtrak/live/playing", 0); settle.value; 0.4.wait; settle.value;
	check.("removed: the patch", [mem.(1), x.get(b.at(1))], [flat, 0]);

	// Saving takes the patch and not what is held.
	strip.(1, 127); check.("save sees the patch", u.states.normal(at.(1, "low_gain")), 64);

	// Another project while it is up
	(1..7).do { |t| load.(t, [90, 70, 100, 60, 170, 64]) };
	sim.turn("/seqtrak/live/project", 3); 2.wait; settle.value; 0.5.wait; settle.value;
	check.("project untouched", [mem.(1), x.get(b.at(1)), u.layers.isHeld(at.(1, "low_gain"))], [[90, 70, 100, 60, 170, 64], 0, false]);
	strip.(1, 127); check.("works in it", mem.(1)[1], 86); strip.(1, 0); check.("and goes back", mem.(1), [90, 70, 100, 60, 170, 64]);
} { |e| e.reportError; failed = failed + 1 }; "boost: % passed, % failed".format(passed, failed).postln; failed.min(1).exit }.fork(AppClock);
)
