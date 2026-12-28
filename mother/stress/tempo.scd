// The same things at one tempo: BPM=5 mother/stress/run tempo.scd. BARS: how many bars of a loop. Writes to P1 and P2 of SYNTH1 to SAMPLER and the
// drums without the kick, which have to be empty. Restore with restore.scd.
(
(thisProcess.nowExecutingPath.dirname +/+ "common.scd").load;
~start.({
	var bpm = "BPM".getenv.asInteger, bars = ("BARS".getenv ? "4").asInteger, bar = 240 / bpm, step = bar / 16, u = ~u, s = ~u.sections, notes = List.new, when = Dictionary.new, sends = List.new, send = ~x.send, old = ~x.onTick;
	var tracks = (2..11), launch, name = bpm.asString ++ " BPM", counts, p = ~u.patterns, spread, wait;
	MIDIIn.addFuncTo(\noteOn, { |source, c, n, v| if(v > 0 and: { c > 0 }) { notes.add([Main.elapsedTime, c + 1, n, ~x.ticks]) } });
	~x.onTick = { |c| when[c] = Main.elapsedTime; old.value(c) };
	~x.send = { |b| if(b.size > 5 and: { b[2] == 16r10 }) { sends.add([Main.elapsedTime, (b[6] << 16 & 16rFF0000) | (b[7] & 127 << 8) | (b[8] & 127)]) }; send.value(b) };
	wait = { |tick, extra = 0| ~until.({ ~x.ticks >= tick }, bar * 6 + 3); if(extra > 0) { extra.wait } };
	~set.("live/playing", 0); ~set.("project/tempo", bpm); tracks.do { |t| ~set.(~path.(t, "pattern_select"), 1) }; ~set.("track/1/pattern_select", 0); ~settle.(); (step.min(0.5) + 0.2).wait;
	// P1 plays note 60 on every second step, P2 note 64
	[1, 0].do { |slot|
		tracks.do { |t| ~set.(~path.(t, "pattern_select"), slot) }; ~settle.(); 0.2.wait;
		tracks.do { |t| ~write.(t, slot, 16, 8.collect { |k| var i = k * 2, n = 60 + (slot * 4); if(t < 8) { [i, n, 50, 0, 60] } { [i * 120 >> 7, i * 120 & 127, 0, n, 50, 0, 0, 60] } }) }
	};
	~x.read(tracks.collect { |t| (1..2).collect { |i| ~at.(~path.(t, "pattern_" ++ i ++ "_step")) } }.flat); tracks.do { |t| ~set.(~path.(t, "mute"), 0) }; ~settle.(); 0.4.wait; ~settle.();
	s.storeAt(0, 0); tracks.do { |t| ~set.(~path.(t, "pattern_select"), 1) }; ~set.("track/3/volume", 60); ~settle.(); 0.4.wait; ~settle.(); s.storeAt(0, 1);
	s.launch(0); ~settle.(); 0.5.wait; ~settle.();

	~clear.value; ~set.("live/playing", 1); ~until.({ when[0].notNil }, 4); wait.(96);
	~say.(name, "clock: bar s", when[96] - when[0], "should be", bar, "notes in bar 1:", notes.count { |n| n[0] < (when[96] - (step / 2)) }, "of 80");

	// What happened around a change at a tick: how early superglue sent it, when the new notes came, and which tracks were late
	spread = { |what, at, new|
		var time = when[at], a = notes.select { |n| (n[0] - time).abs < (step * 3) }, first = a.select { |n| n[2] == new and: { n[0] > (time - (step * 0.9)) } }, wrong = a.select { |n| n[2] != new and: { n[0] > (time - (step * 0.5)) } };
		var early = sends.select { |q| q[0] > (time - (step * 7).max(0.3)) and: { q[0] <= (time + 0.05) } };
		~say.(name, what, "sent ms before the bar", if(early.isEmpty) { "nothing" } { (time - early.first[0] * 1000).round(0.1) }, "to", if(early.isEmpty) { "-" } { (time - early.last[0] * 1000).round(0.1) }, "messages", early.size,
			"first new note ms", if(first.isEmpty) { "none" } { (first.first[0] - time * 1000).round(0.1) }, "wrong notes after the bar", wrong.size, "tracks", wrong.collect(_[1]).asSet.size)
	};
	// Launch: the other moment at the next bar
	sends.clear; s.select(0, 1); s.waiting !? { |w| var at = w[\at]; ~say.(name, "launch asked at tick", ~x.ticks, "for", at); wait.(at, (step * 3).min(1.2)); spread.("launch:", at, 64) };
	// A loop of both, one bar each
	s.setLoop(0, 0, 1); ~until.({ s.waiting.notNil }, bar * 2); { var at = s.waiting !? { |w| w[\at] };
		at !? { bars.do { |k| var tick = at + (k * 96); wait.(tick, (step * 3).min(1.2)); spread.("loop step" + (k + 1) ++ ":", tick, if(~val.("track/2/pattern_select") == 0) { 60 } { 64 }) } } }.value;
	~say.(name, "is an edit allowed during such a loop:", 96.collect { |i| s.isNear.not }.includes(true), "now near", s.isNear, "until", s.untilNext);
	s.leave;

	// Edits of a pattern that doesn't play, while all play. P3 is empty and becomes a copy.
	[[2, "drum"], [8, "synth"]].do { |a| var r, t = Main.elapsedTime, now = p.selected(a[0]), other = 1 - now;
		p.double(a[0], other, { |x| r = x }); ~until.({ r.notNil }, 20); ~say.(name, "edit", a[1], "double another pattern:", r, "s", Main.elapsedTime - t); r = nil; t = Main.elapsedTime;
		p.clear(a[0], other, { |x| r = x }); ~until.({ r.notNil }, 20); ~say.(name, "edit", a[1], "clear another pattern:", r, "s", Main.elapsedTime - t); r = nil; t = Main.elapsedTime;
		p.double(a[0], now, { |x| r = x }); ~until.({ r.notNil }, 20); ~say.(name, "edit", a[1], "double the one that plays:", r, "s", Main.elapsedTime - t) };

	// A movement: a ramp over half a bar, then one round of it
	{ var q = ~at.("track/8/volume"), m = u.movements, a, seen = List.new, was = u.layers.normal(q), end; a = ~x.ticks; m.toggle(8); end = Main.elapsedTime + (bar / 2).min(4);
		while { Main.elapsedTime < end } { var v = (127 * (1 - ((end - Main.elapsedTime) / (bar / 2).min(4)))).asInteger.clip(0, 127); u.layers.hold(q, \finger, v); m.record(q, v); 0.01.wait };
		m.finish(q); u.layers.release(q, \finger); m.toggle(8); sends.clear; (bar.min(5)).wait; seen = sends.select { |e| e[1] == q.address };
		~say.(name, "movement: length", m.length(q), "messages per s", seen.size / bar.min(5), "largest gap ms while moving", if(seen.size > 1) { ~rank.(seen.collect(_[0]).asArray.differentiate.drop(1), 0.8) * 1000 } { "-" });
		m.remove(q); 0.6.wait; ~settle.(); ~say.(name, "movement gone, value back:", ~ask.([q.address])[0] == [was]) }.value;

	// Note repeat: 1/32 for some beats
	{ var a, played = List.new, r = u.repeat, inst = r.play, gaps; r.instVarPut(\play, { |t, n, v| if(v > 0) { played.add(Main.elapsedTime) }; inst.value(t, n, v) });
		r.press(3); r.add(\test, 2, 72, 50); bar.min(4).wait; r.remove(\test); r.release(3); r.instVarPut(\play, inst); ~midi.note(1, 72, 0); gaps = played.asArray.differentiate.drop(1);
		~say.(name, "note repeat 1/32: notes", played.size, "expected", (bar.min(4) / (step / 2)).round, "gap ms", if(gaps.isEmpty) { 0 } { gaps.mean * 1000 }, "worst off ms", if(gaps.isEmpty) { 0 } { (gaps - (step / 2)).abs.maxItem * 1000 }) }.value;

	// Save and reading a whole project while it plays
	{ var r, t = Main.elapsedTime, a = ~x.ticks; ~clear.value; u.states.save({ |n| r = n }); ~until.({ r.notNil }, 30); t = Main.elapsedTime - t; ~say.(name, "Save:", r, "s", t, "ticks", ~x.ticks - a, "of", t * bpm * 24 / 60, "lag max ms", ~lags.asArray.maxItem * 1000) }.value;
	{ var t = Main.elapsedTime, a = ~x.ticks; ~clear.value; ~x.reload("/seqtrak", 0); 0.1.wait; ~settle.(20); t = Main.elapsedTime - t; ~say.(name, "read the project: s", t, "ticks", ~x.ticks - a, "of", t * bpm * 24 / 60, "lag max ms", ~lags.asArray.maxItem * 1000) }.value;
	~report.(name);
	~x.send = send; ~set.("live/playing", 0); 0.3.wait; ~settle.()
})
)
