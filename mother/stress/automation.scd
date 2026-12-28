// Automation in the SEQTRAK's patterns while superglue moves the same settings. Writes to P1 of SNARE to SAMPLER. Restore with restore.scd.
(
(thisProcess.nowExecutingPath.dirname +/+ "common.scd").load;
~start.({
	var u = ~u, bpm = ("BPM".getenv ? "120").asInteger, bar = 240 / bpm, ccs = List.new, reports = List.new, clear, watch, rate, step = bar / 16, was = IdentityDictionary.new;
	var synth = { |locks| (8.collect { |k| [k * 240 >> 7, k * 240 & 127, 0, 60, 50, 0, 0, 60] }) ++ locks.collect { |l| [l[0] * 120 >> 7, l[0] * 120 & 127, 1, l[1], l[2], 0, 0, 0] } };
	var drum = { |locks| (8.collect { |k| [k * 2, 60, 50, 0, 60] }) ++ locks.collect { |l| [\lock, l[0], l[1], l[2]] } };
	var goes = { |t, cc| ~x.table.control(t - 1, cc) !? { |c| c[1] } };
	MIDIIn.addFuncTo(\control, { |source, c, n, v| ccs.add([Main.elapsedTime, c + 1, n, v]) });
	~x.onAnswer = ~x.onAnswer.addFunc({ |a, d| if(~asked.isNil) { reports.add([Main.elapsedTime, a, d]) } });
	// A setting's value on the SEQTRAK over time, asked directly
	watch = { |p, seconds| var end = Main.elapsedTime + seconds, list = List.new; while { Main.elapsedTime < end } { var d = ~ask.([p.address], 1, 0.1)[0]; d !? { d = p.decode(d); if(list.isEmpty or: { list.last != d }) { list.add(d) } }; 0.01.wait }; list.asArray };
	~set.("live/playing", 0); ~set.("project/tempo", bpm); (1..11).do { |t| ~set.(~path.(t, "pattern_select"), 0) }; ~settle.(); 0.4.wait;
	~say.("controls lead to", [[9, 74], [9, 71], [9, 7], [9, 10], [9, 91], [9, 94], [3, 74], [3, 91], [3, 94], [3, 20], [3, 7], [3, 10]].collect { |c| c ++ [goes.(*c)] });

	// Which controls does it keep, in notes of a synth and steps of a drum?
	[74, 71, 7, 10, 91, 94, 20].do { |cc|
		var a, b; ~write.(9, 0, 16, synth.([[0, cc, 20], [8, cc, 100]])); ~write.(3, 0, 16, drum.([[0, cc, 20], [8, cc, 100]])); 0.1.wait;
		a = ~ask.((0..11).collect { |i| 16r751000 | i }).select { |d| d.notNil and: { d.size > 2 } and: { d[2] == 1 } }; b = ~ask.([0, 8].collect { |s| 16r705200 | s });
		~say.("stored CC", cc, "synth:", a, "drum:", b)
	};

	// One setting on each: a different value on every step, then only on the first
	[[9, 74, synth], [9, 91, synth], [3, 91, drum], [3, 74, drum], [9, 10, synth], [9, 7, synth]].do { |c|
		var t = c[0], cc = c[1], path = goes.(t, cc), p = path !? { ~x.table.at(path.asString) }, normal, a;
		p !? {
			normal = p.decode(~ask.([p.address])[0]); was[p] = normal; ~x.read([p]); ~settle.();
			~write.(t, 0, 16, c[2].value(16.collect { |s| [s, cc, 20 + (s * 5)] })); ccs.clear; reports.clear;
			~set.("live/playing", 1); 0.5.wait; a = watch.(p, bar);
			~say.("automation", t, "CC", cc, path, "normal", normal, "| asked for a bar:", a.keep(20), "| sent by itself: CCs", ccs.count { |x| x[2] == cc }, "reports", reports.count { |x| x[1] == p.address }, "| superglue thinks", ~x.get(p));
			// superglue sets it in the middle
			~x.set(p, 5); ~say.("   set to 5 meanwhile:", watch.(p, bar).keep(20));
			// It holds it for a while, like a punch-in or a strip of the master, and lets go
			u.layers.hold(p, \stress, 110); ~say.("   held at 110:", watch.(p, bar).keep(20), "normal value now", u.layers.normal(p)); u.layers.release(p, \stress); 0.6.wait;
			~set.("live/playing", 0); 0.6.wait; ~say.("   stopped: SEQTRAK", p.decode(~ask.([p.address])[0]), "superglue", ~x.get(p), "before it was", normal);
			// Only the first step has a value
			~x.set(p, normal); ~settle.(); 0.5.wait; ~write.(t, 0, 16, c[2].value([[0, cc, 100]])); ~set.("live/playing", 1); 0.4.wait; ~say.("   only step 1 = 100:", watch.(p, bar)); ~x.set(p, 30); ~say.("   and set to 30:", watch.(p, bar * 1.5)); ~set.("live/playing", 0); 0.5.wait;
			~say.("   stopped: SEQTRAK", p.decode(~ask.([p.address])[0]), "superglue", ~x.get(p)); ~x.set(p, normal); ~settle.(); 0.5.wait
		}
	};
	// A moment that is stored while automation runs
	{ var q = ~at.("track/9/sound/reverb_send"), n = was[q] ? ~x.get(q), i; ~write.(9, 0, 16, synth.([[0, 91, 100]])); u.sections.storeAt(7, 7); ~set.("live/playing", 1); 1.wait; ~settle.(); u.sections.storeAt(7, 6);
		i = u.sections.params.indexOf(q); ~say.("moment stored before / during automation", u.sections.moments[7][7] !? { |m| m[i] }, u.sections.moments[7][6] !? { |m| m[i] }); ~set.("live/playing", 0); 0.5.wait; ~x.set(q, n); ~settle.() }.value;

	// As much automation as fits: 4 controls on every step of 10 tracks
	[120, 300].do { |b|
		~set.("project/tempo", b); ~settle.(); 0.4.wait;
		(2..11).do { |t| var l = 16.collect { |s| [74, 71, 91, 94].collect { |cc| [s, cc, s * 7] } }.flatten(1); ~write.(t, 0, 16, if(t < 8) { drum.(l) } { synth.(l) }) };
		ccs.clear; reports.clear; ~set.("live/playing", 1); 1.wait; ~clear.value; { var n = ccs.size, r = reports.size, k = ~x.ticks; 6.wait; ~say.("full automation at", b, "BPM: CCs per s", ccs.size - n / 6, "reports per s", reports.size - r / 6, "ticks", ~x.ticks - k, "of", 6 * b * 24 / 60) }.value; ~report.("full automation");
		{ var q = ~ask.([~at.("project/tempo").address], 1, 1); ~say.("still answers", q[0].notNil) }.value;
		~set.("live/playing", 0); 0.5.wait
	};
	was.keysValuesDo { |p, raw| ~x.set(p, raw) }; ~settle.()
})
)
