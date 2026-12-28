// Everything at once for MINUTES: 10 tracks play, a loop of two moments, 8 movements, note repeat, moving strips, an edit and a Save, and a tempo jump every minute.
// To learn: slow leaks only show in a long run, so every minute prints one line that should look like the first one at that tempo.
(
(thisProcess.nowExecutingPath.dirname +/+ "common.scd").load;
~start.({
	var u = ~u, s = ~u.sections, p = ~u.patterns, tracks = (2..11), minutes = ("MINUTES".getenv ? "30").asInteger, tempos = [120, 300, 60, 200, 20, 120, 160, 90, 240, 140], notes = 0, repeats = 0, errors = 0, moving = false, dict = IdentityDictionary.new, begin;
	MIDIIn.addFuncTo(\noteOn, { |source, c, n, v| if(v > 0) { if(c > 0 and: { n == 60 or: { n == 64 } }) { notes = notes + 1 } } });
	~set.("live/playing", 0); ~set.("project/tempo", 120); ~set.("track/1/pattern_select", 0); ~settle.(); 0.3.wait;
	[1, 0].do { |slot|
		tracks.do { |t| ~set.(~path.(t, "pattern_select"), slot) }; ~settle.(); 0.2.wait;
		tracks.do { |t| ~write.(t, slot, 16, 8.collect { |k| var i = k * 2, n = 60 + (slot * 4); if(t < 8) { [i, n, 50, 0, 60] } { [i * 120 >> 7, i * 120 & 127, 0, n, 50, 0, 0, 60] } }) }
	};
	~x.read(tracks.collect { |t| (1..2).collect { |i| ~at.(~path.(t, "pattern_" ++ i ++ "_step")) } }.flat); tracks.do { |t| ~set.(~path.(t, "mute"), 0) }; ~settle.(); 0.4.wait; ~settle.();
	// 8 movements that change on every tick
	[4, 5, 6, 7, 8, 9, 10, 11].do { |t| var q = ~at.(~path.(t, "pan")); dict[q] = 96.collect { |i| 64 + (40 * sin(i / 96 * 2pi + t)).round.asInteger } };
	u.movements.replace(dict); ~settle.(); s.storeAt(0, 0); tracks.do { |t| ~set.(~path.(t, "pattern_select"), 1) }; ~settle.(); 0.4.wait; ~settle.(); s.storeAt(0, 1);
	~set.("live/playing", 1); ~until.({ ~x.ticks >= 48 }); s.setLoop(0, 0, 1);
	{ loop { if(moving) { 4.do { |i| ~apc.noteOn(0, 82 + i, 127); 25.do { |k| ~apc.bend(i, 6000 + (k * 100)); 0.02.wait }; ~apc.noteOff(0, 82 + i) } }; 1.wait } }.fork(AppClock);
	begin = Main.elapsedTime;
	minutes.do { |m|
		var bpm = tempos.wrapAt(m), end = begin + ((m + 1) * 60), a, n, t0, edit = "-", saved = "-", r;
		~set.("project/tempo", bpm); 1.5.wait; ~settle.(); ~clear.value; a = ~x.ticks; n = notes; t0 = Main.elapsedTime; moving = true;
		u.repeat.press(3); u.repeat.add(\test, 2, 72, 40); 15.wait; u.repeat.remove(\test); u.repeat.release(3); ~midi.note(1, 72, 0);
		if(m % 5 == 0) { r = nil; p.double(2, ~x.get(~at.("track/2/pattern_select")), { |x| r = x }); ~until.({ r.notNil }, 15); edit = r; r = nil; u.states.save({ |x| r = x }); ~until.({ r.notNil }, 20); saved = r };
		while { Main.elapsedTime < (end - 1) } { 0.1.wait }; moving = false;
		{ var time = Main.elapsedTime - t0, k = ~x.ticks - a; ~say.("minute", m + 1, bpm, "BPM ticks", k, "of", (time * bpm * 24 / 60).round, "notes", notes - n, "of about", (k / 96 * 80).round, "pending", ~x.pending, "answers", ~ask.([~at.("project/tempo").address], 1, 1)[0].notNil, "edit", edit, "save", saved) }.value;
		~report.("  "); while { Main.elapsedTime < end } { 0.05.wait }
	};
	u.movements.replace(IdentityDictionary.new); ~set.("live/playing", 0); 0.5.wait; ~set.("project/tempo", 120); ~settle.()
})
)
