// Macros: eight strips on Device that fit the loaded sound, and Boost for the synths, with a simulated SEQTRAK and APC64.
// The numbers are from the sounds' own calibration ("Alpine Horn" and "Venetian Blinds").
// mother/tests/run macros.scd
(
var x = Seqtrak.new, sim = SeqtrakSimulator(x), apc = APC64.new, asim = APC64Simulator(apc), u, m, s;
var passed = 0, failed = 0;
var check = { |name, got, want| if(got == want) { passed = passed + 1 } { failed = failed + 1; "FAILED %: got %, expected %".format(name, got.asCompileString, want.asCompileString).postln } };
var settle = { 0.05.wait; while { x.pending > 0 } { 0.02.wait }; 0.05.wait };
var rest = { settle.value; 0.4.wait; settle.value };
var at = { |name, t = 8| x.table.at("/seqtrak/track/" ++ t ++ "/" ++ name) };
var mem = { |name, t = 8| var p = at.(name, t); p.decode(sim.memory[p.address]) };
var put = { |name, v, t = 8| var p = at.(name, t); sim.memory[p.address] = p.encode(v) };
var move = { |i, v, t = 8| x.set(m.stripsOf(t)[i], v); rest.value };
var names = { u.shown.collect { |c| c !? { c[0] } } };
// Settings of a sound: name -> its own value
var horn = [["sound/name", "Alpine Horn"], ["sound/lfo/tempo_sync", 0], ["sound/insertion_a/type", 432], ["sound/filter_cutoff_frequency", 64], ["sound/filter_resonance_width", 64],
	["sound/feg_decay_time", 64], ["sound/feg_depth", 64], ["sound/aeg_attack_time", 64], ["sound/aeg_decay_time", 64], ["sound/aeg_sustain_level", 64], ["sound/aeg_release_time", 64],
	["sound/feg_attack_time", 64], ["sound/feg_sustain_level", 64], ["sound/feg_release_time", 64], ["sound/volume", 98], ["element/1/peg_depth", 69], ["element/2/peg_depth", 69], ["element/3/peg_depth", 69],
	["element/2/lfo_pmod_depth", 3], ["element/2/fine_tune", 78], ["sound/reverb_send", 0], ["sound/variation_send", 0],
	["sound/3bandeq_low_gain", 67], ["sound/3bandeq_mid_gain", 69], ["sound/3bandeq_high_gain", 64]];
var give = { |list, t = 8| list.do { |p| put.(p[0], p[1], t) } };
var new = { |list, t = 8| give.(list, t); x.program(t - 1); 0.9.wait; rest.value };
var renamed = { |name| [["sound/name", name]] ++ horn.drop(1) };
var state = { horn.collect { |p| mem.(p[0]) } }, own = horn.flop[1], held = { m.targetsOf(8).keys.any { |p| u.layers.isHeld(p) } };
{ try {
	Macros.load;
	Macros.sounds["One Tag"] = ["One Tag", "Lead", "Hoover", "", "main;second;sub", "", ""]; Macros.sounds["Other Tag"] = ["Other Tag", "Lead", "", "Canyon", "main;second;sub", "", ""];
	Macros.sounds["No Tag"] = ["No Tag", "Lead", "Nonsense", "", "main", "", "1;2;-3;-4"];
	apc.check; 0.3.wait;
	u = Surface(x, apc, {}); m = u.macros; settle.value;
	u.selectTrack(8); u.selectMode(\device); rest.value;

	// Which page
	check.("unknown sound: the usual pages", [m.page(8), m.boost(8), names.value != nil], [nil, nil, true]);
	new.(horn); s = m.stripsOf(8);
	check.("our sound: only macros", [u.shown.collect { |c| c[1] }, names.value[0].isString, u.pages.size], [s.keep(8), true, 1]);
	check.("at rest", [s.collect { |p| x.get(p) == p.rest }.every(_ == true), state.value], [true, own]);
	["Alpine Horn_edit01", "One Tag", "Other Tag"].do { |n| new.(renamed.(n)); check.(n, u.shown.collect { |c| c[1] } == s.keep(8), true) };
	["No Tag", "Alpine Hor", "Init"].do { |n| new.(renamed.(n)); check.(n, [m.page(8), m.boost(8), u.shown.any { |c| c.notNil and: { s.includes(c[1]) } }], [nil, nil, false]) };
	check.("other tracks", [m.page(1), m.page(7), m.page(10)], [nil, nil, nil]);
	new.(horn);

	// Both ends, as calibrated. Strips from 1.
	[[1, 0, "sound/filter_cutoff_frequency", 12], [1, 127, "sound/filter_cutoff_frequency", 116], [1, 127, "sound/feg_decay_time", 72], [2, 127, "sound/filter_resonance_width", 73], [3, 127, "sound/feg_depth", 84],
		[4, 0, "sound/aeg_sustain_level", 26], [4, 0, "sound/volume", 104], [4, 127, "sound/aeg_attack_time", 93], [5, 127, "element/3/peg_depth", 109], [6, 127, "element/2/lfo_pmod_depth", 13], [8, 127, "sound/reverb_send", 127],
		[9, 127, "sound/3bandeq_low_gain", 81], [9, 127, "sound/3bandeq_high_gain", 51], [9, 127, "sound/volume", 77]].do { |c|
		move.(c[0] - 1, c[1]); check.("strip % at %: %".format(c[0], c[1], c[2]), absdif(mem.(c[2]), c[3]) <= 1, true);
		move.(c[0] - 1, s[c[0] - 1].rest); check.("strip % goes back".format(c[0]), [state.value, held.value], [own, false])
	};
	{
		var p = m.slider(8)[0], before = p.decode(sim.memory[p.address]);
		check.("the insert has a first slider", p.notNil, true); move.(6, 127); check.("it moves", p.decode(sim.memory[p.address]) != x.valueOf(p).min, true);
		move.(6, s[6].rest); check.("and goes back", u.layers.isHeld(p), false)
	}.value;

	// Several strips on one setting add up, in any order.
	move.(0, 127); move.(7, 127); { var both = mem.("sound/filter_cutoff_frequency"); check.("both on the cutoff", both < 116 and: { both > 45 }, true);
	move.(0, 64); check.("one left", absdif(mem.("sound/filter_cutoff_frequency"), 45) <= 1, true); move.(0, 127); check.("the same again", mem.("sound/filter_cutoff_frequency"), both) }.value;
	move.(0, 64); move.(7, 0); check.("all back", [state.value, held.value], [own, false]);
	// Boost and Shape on the volume, and a knob on the SEQTRAK below them
	move.(8, 127); move.(3, 0); check.("volume: both", absdif(mem.("sound/volume"), 83) <= 2, true); move.(3, 64); move.(8, 0); check.("volume back", mem.("sound/volume"), 98);
	// Changed below while it is up: the change stays.
	move.(0, 127); u.layers.set(at.("sound/filter_cutoff_frequency"), 50); move.(0, 64); check.("a change underneath stays", mem.("sound/filter_cutoff_frequency"), 50); x.set(at.("sound/filter_cutoff_frequency"), 64); rest.value;

	// By finger, with its text. The middle holds a little.
	{
		var swipe = { |from, to| apc.noteOn(0, 82, 127); apc.bend(0, (from * 16383).asInteger); 20.do { |k| apc.bend(0, (from + (to - from * (k + 1) / 20) * 16383).asInteger) }; apc.noteOff(0, 82) };
		swipe.(0.02, 1); check.("shown", asim.text[1], "+100%"); rest.value; check.("moved", absdif(mem.("sound/filter_cutoff_frequency"), 116) <= 1, true);
		x.set(s[0], 64); rest.value; check.("back", state.value, own)
	}.value;

	// Saving takes the sound and not what is held.
	move.(0, 127); check.("save sees the sound", u.states.normal(at.("sound/filter_cutoff_frequency")), 64);
	// Another sound while it is up: starts at rest, and nothing of the old one is sent to it.
	{
		var other = renamed.("Air Raid Practice"); other[3] = ["sound/filter_cutoff_frequency", 80]; other[14] = ["sound/volume", 90];
		move.(8, 127); new.(other); check.("new sound untouched", state.value, other.flop[1]); check.("at rest again", s.collect { |p| x.get(p) == p.rest }.every(_ == true), true);
		move.(0, 127); check.("from its own value", mem.("sound/filter_cutoff_frequency") > 116, true); move.(0, 64); check.("and back to it", mem.("sound/filter_cutoff_frequency"), 80);
		give.(horn); x.program(7); x.set(s[0], 127); 1.wait; rest.value; check.("moved before the new sound is known: that was the old one's strip", [x.get(s[0]), state.value], [64, own]);
		x.program(7); x.set(s[0], 127); 1.wait; rest.value; check.("the same sound again: waits for its values", absdif(mem.("sound/filter_cutoff_frequency"), 116) <= 1, true); move.(0, 64); check.("which is known", state.value, own);
		move.(0, 127); new.(renamed.("Init")); check.("to a sound that isn't ours", [state.value.drop(1), m.page(8)], [own.drop(1), nil]);
		new.(horn); check.("and back to ours", [u.shown[0][1] === s[0], state.value], [true, own])
	}.value;

	// The name is read letter by letter. A sound change in the middle must not mix two of them.
	{
		var seen = Set.new, watch = { |o, what, p, raw| if(what == \value and: { p === at.("sound/name") }) { seen.add(raw) } };
		x.addDependant(watch);
		[0.004, 0.012, 0.02, 0.03].do { |w|
			give.(renamed.("Air Raid Practice")); x.forget([at.("sound/name")]); x.read([at.("sound/name")]); w.wait;
			give.(horn); x.program(7); 0.9.wait; rest.value; check.("known after a change in the middle (%)".format(w), [x.get(at.("sound/name")), m.page(8).notNil], ["Alpine Horn", true])
		};
		x.removeDependant(watch); check.("no mixed names", seen.reject { |n| ["Alpine Horn", "Air Raid Practice"].includesEqual(n) }.asArray, [])
	}.value;

	// The other synth track is its own.
	new.(horn, 9); move.(0, 127, 9); check.("track 9 alone", [absdif(mem.("sound/filter_cutoff_frequency", 9), 116) <= 1, state.value], [true, own]); x.program(7); 0.9.wait; rest.value; check.("and keeps it", x.get(m.stripsOf(9)[0]), 127); move.(0, 64, 9);

	// Another insert effect while the strip is up: the new one is known first, and the old one isn't held.
	{
		var old = m.slider(8), type = at.("sound/insertion_a/type");
		move.(6, 127); sim.turn("/seqtrak/track/8/sound/insertion_a/type", 896); 0.5.wait; rest.value;
		check.("old insert settings let go", old.any { |p| m.targetsOf(8)[p].isNil and: { u.layers.isHeld(p) } }, false);
		move.(6, s[6].rest); sim.turn("/seqtrak/track/8/sound/insertion_a/type", 432); 0.5.wait; rest.value; check.("nothing held", held.value, false)
	}.value;
	// The LFO in time with the beat: its speed is another setting.
	new.(renamed.("Venetian Blinds").collect { |p| if(p[0] == "sound/lfo/tempo_sync") { [p[0], 1] } { p } } ++ [["sound/lfo/tempo_speed", 17]]);
	{ var i = m.page(8).drop(1).detectIndex { |c| m.targetsOf(8)[at.("sound/lfo/tempo_speed")].any { |z| s[z[0]] === c[1] } };
	move.(i, 127); check.("synced speed", absdif(mem.("sound/lfo/tempo_speed"), 21) <= 1, true); move.(i, s[i].rest); check.("synced speed back", mem.("sound/lfo/tempo_speed"), 17) }.value;
	new.(horn);

	// Recorded as a movement
	u.selectMode(\device); u.movements.toggle(8); sim.turn("/seqtrak/live/playing", 1); 0.05.wait;
	apc.noteOn(0, 82, 127); apc.bend(0, 8192); x.tick; 30.do { |k| apc.bend(0, 8192 + (k * 270)); x.tick }; apc.noteOff(0, 82);
	check.("movement", u.movements.has(s[0]), true);
	{ var seen = 96.collect { x.tick; 0.01.wait; x.get(at.("sound/filter_cutoff_frequency")) }.asSet; check.("moves the sound", seen.size > 5, true) }.value;
	u.movements.removeTrack(8); u.movements.toggle(8); sim.turn("/seqtrak/live/playing", 0); rest.value; rest.value;
	check.("removed: the sound", [state.value, x.get(s[0])], [own, 64]);

	// Boost is strip 8 of the Channel Strip.
	u.selectMode(\channel); rest.value; check.("on strip 8", [u.shown[7][0], u.shown[7][1] === m.boost(8)], ["Boost", true]);
	u.selectTrack(1); rest.value; check.("drums have their own", u.shown[7][1] === u.boost.at(1), true); u.selectTrack(10); rest.value; check.("none on DX", u.shown[7], nil); u.selectTrack(8);

	// Another project while it is up
	move.(0, 127); move.(8, 127); give.(horn.collect { |p| if(p[0] == "sound/filter_cutoff_frequency") { [p[0], 70] } { p } });
	sim.turn("/seqtrak/live/project", 3); 2.wait; rest.value;
	check.("project untouched", [state.value[3], state.value.drop(4), s.collect { |p| x.get(p) == p.rest }.every(_ == true), held.value], [70, own.drop(4), true, false]);
	move.(0, 127); check.("works in it", mem.("sound/filter_cutoff_frequency") > 116, true); move.(0, 64); check.("and goes back", mem.("sound/filter_cutoff_frequency"), 70);
} { |e| e.reportError; failed = failed + 1 }; "macros: % passed, % failed".format(passed, failed).postln; failed.min(1).exit }.fork(AppClock);
)
