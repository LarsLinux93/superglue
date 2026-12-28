// Shared by the stress tests: superglue's own classes on the real SEQTRAK, with a simulated APC64, and what is needed to measure.
// REAL=0 uses the simulated SEQTRAK. Every result is a line that begins with "=".
(
~real = ("REAL".getenv ? "1") == "1";
~x = Seqtrak.new; ~osc = SeqtrakOSC(~x); ~apc = APC64.new; ~asim = APC64Simulator(~apc);
~at = { |path| ~x.table.at("/seqtrak/" ++ path) };
~say = { |what ... rest| ("= " ++ what ++ " " ++ rest.collect { |r| if(r.isFloat) { r.round(0.01) } { r } }.join(" ")).postln };
~settle = { |limit = 10| var end = Main.elapsedTime + limit; 0.05.wait; while { ~x.pending > 0 and: { Main.elapsedTime < end } } { 0.01.wait }; 0.05.wait };
~until = { |f, limit = 10| var end = Main.elapsedTime + limit; while { f.value.not and: { Main.elapsedTime < end } } { 0.002.wait }; f.value };
~rank = { |list, part| if(list.isEmpty) { -1 } { list.copy.sort.at((list.size - 1 * part).round.asInteger) } };
~val = { |path| ~x.get(~at.(path)) };
~set = { |path, raw| ~x.set(~at.(path), raw) };

// Ask the SEQTRAK directly, past the model. Returns the data of each address, or nil where no answer came.
~got = IdentityDictionary.new; ~asked = nil;
~x.onAnswer = ~x.onAnswer.addFunc({ |a, d| if(~asked.notNil and: { ~asked.includes(a) }) { ~got[a] = d } });
~ask = { |addresses, open = 16, limit = 3|
	var end = Main.elapsedTime + limit, sent = 0;
	~got = IdentityDictionary.new; ~asked = IdentitySet.newFrom(addresses);
	while { ~got.size < addresses.size and: { Main.elapsedTime < end } } {
		while { sent < addresses.size and: { sent - ~got.size < open } } { ~x.sendRaw(16r30, addresses[sent], []); sent = sent + 1 };
		0.001.wait
	};
	~asked = nil;
	addresses.collect { |a| ~got[a] }
};
~pc = { |a, b, c, data| ~x.sendRaw(16r10, a << 16 | (b << 8) | c, data) };

// What the ticks and the clock of SuperCollider tell
~ticks = List.new; ~work = List.new; ~lags = List.new;
~probe = {
	var old = ~x.onTick;
	~x.onTick = { |count| var t = Main.elapsedTime; ~ticks.add(t); old.value(count); ~work.add(Main.elapsedTime - t) };
	SystemClock.sched(0, { ~lags.add(Main.elapsedTime - thisThread.seconds); 0.01 })
};
~clear = { ~ticks = List.new; ~work = List.new; ~lags = List.new };
~report = { |name|
	var gaps = ~ticks.asArray.differentiate.drop(1), mean = if(gaps.isEmpty) { 0 } { gaps.mean };
	~say.(name, "ticks", ~ticks.size, "tick ms", mean * 1000, "jitter95 ms", if(gaps.isEmpty) { 0 } { ~rank.((gaps - mean).abs, 0.95) * 1000 }, "gapmax", (gaps.maxItem ? 0) * 1000,
		"| work ms mean", if(~work.isEmpty) { 0 } { ~work.asArray.mean * 1000 }, "max", (~work.asArray.maxItem ? 0) * 1000, "| lag95 ms", ~rank.(~lags.asArray, 0.95) * 1000, "max", (~lags.asArray.maxItem ? 0) * 1000)
};

~start = { |f|
	{ try {
		if(~real) {
			MIDIClient.init(1, 1, verbose: false);
			MIDIClient.sources.do { |s| if(s.device == "SEQTRAK") { MIDIIn.connect(0, s) } };
			MIDIClient.destinations.do { |d| if(d.device == "SEQTRAK") { MIDIOut(0).connect(d) } };
			~midi = SeqtrakMIDI(~x, MIDIOut(0))
		} { ~sim = SeqtrakSimulator(~x) };
		~apc.check; 0.3.wait;
		~u = Surface(~x, ~apc, { |channel, note, velocity| ~midi !? { ~midi.note(channel, note, velocity) } });
		~midi !? { ~u.silence = { ~midi.silence }; ~u.master.onControl = { |c, n, v| ~midi.control(c, n, v) }; ~u.pagePunches.onBend = { |c, v| ~midi.bend(c, v) } };
		~settle.(); 1.wait; ~settle.(20); ~until.({ ~u.master.instVarAt(\ready) }, 10); ~probe.value;
		f.value
	} { |e| ("= ERROR " ++ e.errorString).postln }; ~midi !? { ~midi.silence }; 0.2.wait; "= end".postln; 0.exit }.fork(AppClock)
};

// Notes for a pattern: drums [step, note, velocity, 0, 60, gate, gate, 0], others the 8 bytes of the SEQTRAK
~path = { |t, name| "track/" ++ t ++ "/" ++ name };
~write = { |t, slot, steps, events|    // with the pattern selected. events: lists of bytes for 70 0t or 72 n0
	~pc.(1, 16r10 + t - 1, 16r37, [slot]); 0.02.wait;
	~pc.(16r30, 16r50 + t - 1, 16r16 + (slot * 2), [steps >> 7, steps & 127]); 0.005.wait;
	events.do { |e| if(t < 8) { if(e[0] == \lock) { ~pc.(16r70, t - 1, 1, e.drop(1)) } { ~pc.(16r70, t - 1, 0, e) } } { ~pc.(16r72, t - 8 << 4, 0, e) }; 0.002.wait }
};
)
