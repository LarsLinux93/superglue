// How strips respond: the curve, and the stop in the middle. With a simulated SEQTRAK and a simulated APC64.
(
var passed = 0, failed = 0;
var x = Seqtrak.new, sim = SeqtrakSimulator(x), osc = SeqtrakOSC(x), apc = APC64.new, asim = APC64Simulator(apc), u;
var check = { |what, value, expected|
	if(value == expected) { passed = passed + 1 } { failed = failed + 1; "FAILED %: got %, expected %".format(what, value.asCompileString, expected.asCompileString).postln }
};
var settle = { 0.05.wait; while { x.pending > 0 } { 0.02.wait }; 0.05.wait };
var press = { |note, channel = 0| apc.noteOn(channel, note, 127); apc.noteOff(channel, note) };
var at = { |path| x.table.at("/seqtrak/track/1/" ++ path) };
var put = { |path, raw| var p = at.(path); sim.memory[p.address] = p.encode(raw); x.store(p, raw) };
var get = { |path| x.get(at.(path)) };
var bend = { |i, v| apc.bend(i, (v * 16383).round.asInteger) };
// One swipe: touch, all places in between, let go
var swipe = { |i ... places| apc.noteOn(0, 82 + i, 127); bend.(i, places[0]);
	places.doAdjacentPairs { |a, b| 20.do { |k| bend.(i, a + (b - a * (k + 1) / 20)) } }; apc.noteOff(0, 82 + i) };
{ try {
	(1..11).do { |t| ["volume", "pan", "pattern_select"].do { |n, k| var p = x.table.at("/seqtrak/track/%/%".format(t, n)); sim.memory[p.address] = p.encode([100, 64, 0][k]) } };
	[["sound/insertion_b/type", x.table.slotTypes[\single].detect { |r| x.table.effectName(r) == "LP-HP FILTER" }], ["sound/insertion_b/parameter/1", 256],
		["sound/3bandeq_mid_gain", 64], ["sound/3bandeq_low_gain", 64], ["sound/filter_cutoff_frequency", 64]].do { |v| var p = at.(v[0]); sim.memory[p.address] = p.encode(v[1]) };
	apc.check; 0.3.wait;
	u = Surface(x, apc, {}); settle.value;

	// The curve
	check.("whole way", [Swipe.way(0), Swipe.way(1).round(1e-6)], [0.0, 1.0]);
	check.("finer below, faster above", [Swipe.way(0.3) - Swipe.way(0.1) < 0.2, Swipe.way(1) - Swipe.way(0.8) > 0.35], [true, true]);
	check.("always upwards", 100.collect { |k| Swipe.way(k + 1 / 100) > Swipe.way(k / 100) }.every { |b| b }, true);
	put.("volume", 60); swipe.(0, 0.1, 0.3); check.("a small swipe up", get.("volume").inclusivelyBetween(70, 85), true);
	put.("volume", 60); swipe.(0, 0.8, 1); check.("the same at the top is more", get.("volume") > 105, true);
	put.("volume", 10); swipe.(0, 0.2, 0.9, 0.2); check.("there and back", get.("volume"), 10);
	put.("volume", 100); swipe.(0, 1, 0); check.("volume has no middle", get.("volume"), 0);
	swipe.(0, 0.02, 0.98); check.("one swipe is the whole range", get.("volume"), 127);

	// The encoder sets the curve
	apc.control(0, 90, 1); check.("encoder", [Swipe.fine.round(0.01), asim.text], [0.75, ["Strip curve", "fine 75%"]]);
	20.do { apc.control(0, 90, 1) }; check.("at most the same everywhere", Swipe.fine, 1.0); 30.do { apc.control(0, 90, 127) }; check.("at least", Swipe.fine.round(0.01), 0.2);
	put.("volume", 60); swipe.(0, 0.1, 0.3); check.("finer now", get.("volume").inclusivelyBetween(63, 67), true);
	put.("volume", 60); apc.noteOn(0, 82, 127); bend.(0, 0.3); bend.(0, 0.31); apc.control(0, 90, 10); bend.(0, 0.32); check.("no jump while a finger is on it", absdif(get.("volume"), 60) < 4, true); apc.noteOff(0, 82);
	Swipe.fine = 0.7; asim.pressView(5); 0.3.wait; apc.control(0, 90, 1); check.("not in the APC64's own views", Swipe.fine, 0.7); asim.pressView(0); 0.3.wait;
	apc.noteOn(0, 75, 127); apc.control(0, 90, 1); apc.noteOff(0, 75); check.("not with a button that uses it", Swipe.fine, 0.7);

	// Pan
	press.(123); settle.value;
	[[124, 1, 0], [84, 1, 0], [127, 0.98, 0.02], [65, 1, 0]].do { |c| put.("pan", c[0]); swipe.(0, c[1], c[2]); check.("down from % stops in the middle".format(c[0]), get.("pan"), 64) };
	swipe.(0, 1, 0); check.("again: to the left end", get.("pan"), 1);
	swipe.(0, 0, 1); check.("up: back to the middle", get.("pan"), 64);
	swipe.(0, 0, 1); check.("again: to the right end", get.("pan"), 127);
	swipe.(0, 0, 1); check.("the end stays", get.("pan"), 127);
	put.("pan", 84); swipe.(0, 1, 0, 0.6); check.("after the stop up again, on the same side", get.("pan") > 70, true);
	put.("pan", 64); swipe.(0, 0.5, 0.49, 0.9); check.("a slip at the start doesn't lock it", get.("pan") > 80, true);
	put.("pan", 64); swipe.(0, 0.2, 0.7, 0); check.("from the middle there and back", get.("pan"), 64);
	put.("pan", 100); apc.noteOn(0, 120, 127); swipe.(0, 0.6, 0.4); apc.noteOff(0, 120); check.("Shift is finer", get.("pan").inclusivelyBetween(97, 99), true);
	put.("pan", 100); swipe.(0, 0.6, 0.4); check.("without Shift", get.("pan").inclusivelyBetween(88, 93), true);

	// Others with a middle
	press.(125); settle.value;
	sim.turn("/seqtrak/track/1/sound/insertion_a/type", x.table.slotTypes[\single].detect { |r| x.table.effectName(r) == "VCM EQ 501" }); settle.value;
	check.("which have a middle", [0, 1, 2, 4].collect { |i| u.middle(u.shown[i][1]).notNil }, [true, false, false, true]);
	#[512, 300, 0, 200].do { |v| put.("sound/insertion_b/parameter/1", v); if(v > 256) { swipe.(0, 1, 0) } { swipe.(0, 0, 1) }; check.("filter off from %".format(v), get.("sound/insertion_b/parameter/1"), 256) };
	swipe.(0, 0, 1); check.("high-pass", get.("sound/insertion_b/parameter/1"), 512);
	{ var gain = u.shown[4][1]; x.setNorm(gain, 0.9); swipe.(4, 1, 0); check.("gain to 0 dB", x.text(gain).asFloat, 0.0) }.value;

	// Armed while it plays: through the middle, everything in one swipe
	press.(123); settle.value; u.movements.toggle(1); sim.turn("/seqtrak/live/playing", 1); 0.05.wait;
	bend.(0, 0); put.("pan", 127); apc.noteOn(0, 82, 127); bend.(0, 1); 20.do { |k| bend.(0, 1 - (k + 1 / 20)) };
	check.("recording goes through", [get.("pan"), u.movements.isRecording(at.("pan"))], [1, true]); apc.noteOff(0, 82);
	u.movements.removeTrack(1); u.movements.toggle(1); put.("pan", 124); swipe.(0, 1, 0); check.("not armed any more", get.("pan"), 64);
} { |e| e.reportError; failed = failed + 1 }; "swipes: % passed, % failed".format(passed, failed).postln; failed.min(1).exit }.fork(AppClock);
)
