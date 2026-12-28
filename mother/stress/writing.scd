// How long does the SEQTRAK need between erasing a playing pattern, setting its length and writing notes? Writes to P1 of SNARE and SYNTH2.
// Every way is tried at all moments of a step. To learn: a value that is read back correctly can still be too new for the notes.
(
(thisProcess.nowExecutingPath.dirname +/+ "common.scd").load;
~start.({
	var bpm = ("BPM".getenv ? "155").asInteger, rounds = ("ROUNDS".getenv ? "24").asInteger, pause = { |ms| var e = Main.elapsedTime + (ms / 1000); while { Main.elapsedTime < e } { 0.0003.wait } };
	var erase = { |t| ~pc.(1, 16r10 + t - 1, 16r37, [0]) }, length = { |t, n| ~pc.(16r30, 16r50 + t - 1, 16r16, [n >> 7, n & 127]) };
	var notes = { |t, n| (n div: 2).do { |k| var i = k * 2; if(t < 8) { ~pc.(16r70, t - 1, 0, [i, 60, 40, 0, 60]) } { ~pc.(16r72, t - 8 << 4, 0, [i * 120 >> 7, i * 120 & 127, 0, 60, 40, 0, 0, 60]) } } };
	var address = { |t, i| if(t < 8) { 16r704000 + (t - 1 << 8) + (i * 2) } { 16r750000 + (t - 8 << 12) + i } };
	var count = { |t, n| ~ask.((n div: 2).collect { |i| address.(t, i) }).count { |d| d.notNil and: { d.notEmpty } } };
	var ways = [
		["now: erase 15 length 0", { |t, n| erase.(t); pause.(15); length.(t, n); notes.(t, n) }],
		["length, notes 3 times", { |t, n| erase.(t); pause.(15); length.(t, n); notes.(t, n); notes.(t, n); notes.(t, n) }],
		["length erase, wait 100", { |t, n| length.(t, n); erase.(t); pause.(100); notes.(t, n) }],
		["length erase, wait 300", { |t, n| length.(t, n); erase.(t); pause.(300); notes.(t, n) }],
		["length erase, wait 1600", { |t, n| length.(t, n); erase.(t); pause.(1600); notes.(t, n) }],
		["no erase: length, only new notes", { |t, n| length.(t, n); (n div: 4).do { |k| var i = (n div: 2) + (k * 2); ~pc.(16r72, t - 8 << 4, 0, [i * 120 >> 7, i * 120 & 127, 0, 60, 40, 0, 0, 60]) } }],
		["erase, notes, length after", { |t, n| erase.(t); pause.(15); notes.(t, n); length.(t, n) }],
		["the same without length change", { |t, n| erase.(t); pause.(15); notes.(t, 16) }]
	];
	[2, 9].do { |t| ~set.(~path.(t, "pattern_select"), 0) }; ~set.("project/tempo", bpm); ~settle.(); 0.3.wait; ~set.("live/playing", 1); 0.6.wait;
	[9].do { |t| ways.do { |w|
		var short = 0, none = 0, wrong = 0, lost = List.new, later = List.new;
		rounds.do { |r|
			var n, got, len; ~write.(t, 0, 16, []); 0.03.wait; notes.(t, 16); 0.04.wait;
			~until.({ ~x.ticks % 6 == 0 }); pause.(15000 / bpm * r / rounds);
			w[1].(t, 32); 0.05.wait; n = count.(t, 32); if(w == ways.last and: { n == 8 }) { n = 16 }; if(n < 16) { 0.3.wait; later.add(count.(t, 32)); 1.6.wait; later.add(count.(t, 32)) }; len = ~ask.([16r305016 + (t - 1 << 8)])[0];
			case { n == 16 } { } { n == 8 } { short = short + 1; lost.add((100 * r / rounds).round) } { n == 0 } { none = none + 1; lost.add((100 * r / rounds).round) } { wrong = wrong + 1; lost.add([n, (100 * r / rounds).round]) };
			if(len != [0, 32]) { lost.add("length" + len) }
		};
		~say.(bpm, "track", t, w[0], "| second half missing", short, "all missing", none, "other", wrong, "of", rounds, "at % of the step", lost.asArray, "read after 0.3 s and 1.9 s", later.asArray)
	} };
	~set.("live/playing", 0); 0.3.wait; [2, 9].do { |t| ~write.(t, 0, 16, []) }; ~set.("project/tempo", 120); 0.2.wait
})
)
