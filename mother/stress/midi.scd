// The limits of the SEQTRAK's MIDI: questions, settings, notes and controls, each faster until something gets lost.
// Writes to P1 of every track, which has to be empty, and to settings that it puts back. Restore with restore.scd afterwards.
(
(thisProcess.nowExecutingPath.dirname +/+ "common.scd").load;
~start.({
	var names = ["pan", "sound/reverb_send", "sound/variation_send", "sound/3bandeq_low_gain", "sound/3bandeq_mid_gain", "sound/3bandeq_high_gain", "sound/aeg_attack_time", "sound/aeg_decay_time", "sound/aeg_release_time", "sound/filter_cutoff_frequency", "sound/cutoff_frequency"];
	var params = (1..11).collect { |t| names.collect { |n| ~at.(~path.(t, n)) } }.flat.reject(_.isNil), addresses, old, notes = 0, controls = 0, tests, alive, count, fill;
	alive = { if(~ask.([~at.("live/project").address], 1, 1)[0].isNil) { ~say.("ERROR it doesn't answer any more"); Error("stopped").throw } };
	count = { |f| var a = ~x.ticks, t = Main.elapsedTime, r; r = f.value; [r, ~x.ticks - a, (Main.elapsedTime - t) * 48] };    // ticks that came, and that should have at 120 BPM
	MIDIIn.addFuncTo(\noteOn, { |source, c, n, v| if(v > 0) { notes = notes + 1 } }); MIDIIn.addFuncTo(\control, { controls = controls + 1 });
	old = ~ask.(params.collect(_.address)); params = params.select { |p, i| old[i].notNil and: { old[i].size == 1 } }; old = params.collect { |p| ~ask.([p.address])[0] };
	~say.("settings used", params.size, "tempo", ~val.("project/tempo"), "playing", ~val.("live/playing"));
	~set.("project/tempo", 120); ~settle.();

	tests = { |name|
		{ var times = 100.collect { var t = Main.elapsedTime; ~ask.([~at.("project/tempo").address], 1, 1); Main.elapsedTime - t }; ~say.(name, "one question ms: middle", ~rank.(times, 0.5) * 1000, "95%", ~rank.(times, 0.95) * 1000, "longest", times.maxItem * 1000) }.value;
		addresses = params.collect(_.address);
		[1, 4, 16, 32, 64, 128].do { |open|
			var t = Main.elapsedTime, missing = 0, n = 0, r;
			r = count.({ 4.do { missing = missing + ~ask.(addresses, open, 2).count(_.isNil); n = n + addresses.size } }); t = Main.elapsedTime - t;
			~say.(name, "questions open", open, "per s", n / t, "lost", missing, "of", n, "| ticks", r[1], "of", r[2]); 0.3.wait
		}; alive.value;
		[4, 2, 1, 0.5, 0].do { |gap|
			var lost = 0, t, rate = 0, r;
			r = count.({ [1, 0].do { |by|
				t = Main.elapsedTime;
				params.do { |p, i| var v = old[i][0]; if(by == 1) { v = if(v > p.value.min) { v - 1 } { v + 1 } }; ~x.sendRaw(16r10, p.address, [v]); if(gap > 0) { t = t + (gap / 1000); while { Main.elapsedTime < t } { 0.0002.wait } } };
				0.25.wait;
				~ask.(addresses).do { |d, i| var v = old[i][0], p = params[i]; if(by == 1) { v = if(v > p.value.min) { v - 1 } { v + 1 } }; if(d != [v]) { lost = lost + 1 } }
			} });
			~say.(name, "settings with gap ms", gap, "lost", lost, "of", params.size * 2, "| ticks", r[1], "of", r[2]); alive.value
		};
		[4, 2, 1, 0.5].do { |gap|
			var n = 200, t; controls = 0; t = Main.elapsedTime;
			n.do { |i| ~midi.out.control(i % 7, 91, i % 100); t = t + (gap / 1000); while { Main.elapsedTime < t } { 0.0002.wait } }; 0.5.wait;
			~say.(name, "controls with gap ms", gap, "echoed", controls, "of", n); alive.value
		};
		params.do { |p, i| ~x.sendRaw(16r10, p.address, old[i]); 0.004.wait }
	};
	~clear.value; tests.("stopped"); ~report.("stopped");

	// All tracks play every step
	(1..11).do { |t| ~set.(~path.(t, "pattern_select"), 0) }; ~settle.(); 0.4.wait;
	fill = { |ratchet| (1..11).do { |t|
		~write.(t, 0, 16, if(t < 8) { 16.collect { |s| [s, 60, 40, 0, 60] } } { 16.collect { |s| [s * 120 >> 7, s * 120 & 127, 0, 60, 40, 0, 0, 60] } });
		if(t < 8 and: { ratchet > 0 }) { 16.do { |s| ~pc.(16r70, 16r10 + t - 1, 3, [s, ratchet]); 0.002.wait } }
	} };
	fill.(0); ~set.("live/playing", 1); 1.5.wait;
	{ var a; ~until.({ ~x.ticks % 96 == 90 }); notes = 0; a = ~x.ticks; ~until.({ ~x.ticks >= (a + 192) }); ~say.("notes in 2 bars", notes, "expected", 11 * 32) }.value;
	~clear.value; tests.("playing 176 notes per bar"); ~report.("playing");
	{ var a; ~until.({ ~x.ticks % 96 == 90 }); notes = 0; a = ~x.ticks; ~until.({ ~x.ticks >= (a + 192) }); ~say.("notes in 2 bars", notes, "expected", 11 * 32) }.value;
	~set.("live/playing", 0); 0.5.wait
})
)
