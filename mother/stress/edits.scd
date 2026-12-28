// How often does editing a pattern work while another one plays, and does the playing one skip a note? TEMPOS, ROUNDS, OWN and OTHER
// (steps of the pattern that plays and of the one that is edited). Writes to P1 and P2 of SNARE and SYNTH2.
(
(thisProcess.nowExecutingPath.dirname +/+ "common.scd").load;
~start.({
	var p = ~u.patterns, rounds = ("ROUNDS".getenv ? "4").asInteger, size = [("OWN".getenv ? "16").asInteger, ("OTHER".getenv ? "16").asInteger], heard = 0;
	MIDIIn.addFuncTo(\noteOn, { |source, c, n, v| if(v > 0 and: { n == 60 } and: { [1, 8].includes(c) }) { heard = heard + 1 } });
	[2, 9].do { |t| [1, 0].do { |slot| ~set.(~path.(t, "pattern_select"), slot); ~settle.(); 0.3.wait; ~write.(t, slot, size[slot], []); 0.2.wait; ~write.(t, slot, size[slot], (size[slot] div: 2).collect { |k| var i = k * 2, n = 60 + (slot * 4); if(t < 8) { [i, n, 50, 0, 60] } { [i * 120 >> 7, i * 120 & 127, 0, n, 50, 0, 0, 60] } }) } };
	~x.read([2, 9].collect { |t| (1..2).collect { |i| ~at.(~path.(t, "pattern_" ++ i ++ "_step")) } }.flat); ~settle.(); ~set.("live/playing", 1); 0.5.wait;
	("TEMPOS".getenv ? "120 145 155 165 175 200 240").split($ ).do { |b|
		~set.("project/tempo", b.asInteger); ~settle.(); (0.4 max: (15 / b.asInteger)).wait;
		[2, 9].do { |t| var results = Bag.new, times = List.new, begin, k; p.slowest = 0; ~set.(~path.(11 - t, "mute"), 125);
			~until.({ ~x.ticks % 12 == 3 }, 7); heard = 0; k = ~x.ticks;
			rounds.do { [\double, \restore, \clear, \restore].do { |what| var r, a = Main.elapsedTime, done = { |x| r = x };
				if(what == \restore) { p.restore(t, 0, 1, done) } { p.perform(what, t, 1, done) }; ~until.({ r.notNil }, 60); results.add(r ? \never); times.add(Main.elapsedTime - a) } };
			~until.({ ~x.ticks % 12 == 3 }, 7);
			~say.(b, "BPM", if(t < 8) { "drum" } { "synth" }, results.contents.asString, "longest s", times.maxItem, "| slowest burst ms", p.slowest * 1000, "of a step of", 15000 / b.asInteger, "| notes heard", heard, "of", (~x.ticks - k) / 12); ~set.(~path.(11 - t, "mute"), 0)
		}
	};
	~set.("live/playing", 0); 0.3.wait
})
)
