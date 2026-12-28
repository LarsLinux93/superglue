// What superglue and the box can take, with simulated devices (REAL=0). Everything is made faster until the timing slips.
(
(thisProcess.nowExecutingPath.dirname +/+ "common.scd").load;
~start.({
	var movers = (1..11).collect { |t| ["volume", "pan", "sound/reverb_send", "sound/variation_send"].collect { |n| ~at.(~path.(t, n)) } }.flat, feed, reports, n, t0, lost;
	~sim.turn("/seqtrak/live/playing", 1); 0.1.wait; ~x.started;
	// Clock ticks at a rate, while many settings move
	feed = { |rate, seconds, extra| var next = Main.elapsedTime, end = next + seconds, i = 0;
		{ while { Main.elapsedTime < end } { ~x.tick; extra.value(i); i = i + 1; next = next + (1 / rate); (next - Main.elapsedTime).max(0.0001).wait } }.fork(SystemClock); (seconds + 0.3).wait };
	[0, 8, 24, 44].do { |count|
		~u.movements.forget; ~settle.();
		// loops of a bar, as if they were recorded
		movers.keep(count).do { |p, k| ~u.layers.hold(p, \movement, 60); ~u.movements.instVarAt(\loops)[p] = { |i| (i * (k + 3) * 2 % 120) + 2 } ! 96; ~u.movements.instVarAt(\order).add(p) };
		[2, 48, 120, 240, 480, 960].do { |rate|
			~clear.value; feed.(rate, 1.5); ~report.("movements % at % ticks/s (% BPM)".format(count, rate, rate * 60 / 24)); ~say.("   waiting to be sent", ~x.pending); ~settle.()
		}
	};
	~u.movements.forget; ~settle.();
	// Values that the SEQTRAK reports, as with many knobs or automation
	reports = movers.collect { |p| p.address };
	[250, 500, 1000, 2000, 4000].do { |rate|
		var end; ~clear.value; n = 0; t0 = Main.elapsedTime; end = t0 + 1.5;
		{ while { Main.elapsedTime < end } { (rate / 200).ceil.asInteger.do { var a = reports[n % 44];
			~x.sysex(Int8Array.newFrom([16rF0, 16r43, 16r10, 16r7F, 16r1C, 16r0C, a >> 16, a >> 8 & 127, a & 127, (n div: 44) % 120, 16rF7])); n = n + 1 }; ((n / rate) + t0 - Main.elapsedTime).max(0.0001).wait } }.fork(SystemClock);
		1.8.wait; ~say.("reports wanted", rate, "done per s", n / 1.5, "lag95 ms", ~rank.(~lags.asArray, 0.95) * 1000, "max", ~lags.asArray.maxItem * 1000); ~settle.()
	};
	// Pads, all the way to the note
	n = 200; t0 = Main.elapsedTime; n.do { ~apc.noteOn(6, 0, 100); ~apc.noteOff(6, 0) }; ~say.("a pad ms", Main.elapsedTime - t0 / n * 1000);
	t0 = Main.elapsedTime; 100.do { |i| ~apc.bend(0, i * 160) }; ~say.("a strip move ms", Main.elapsedTime - t0 / 100 * 1000);
	t0 = Main.elapsedTime; 20.do { ~u.drawAll }; ~say.("whole surface ms", Main.elapsedTime - t0 / 20 * 1000);
	t0 = Main.elapsedTime; ~clear.value; ~x.reload("/seqtrak", 0); ~until.({ ~x.pending > 0 }, 1); ~settle.(20); ~say.("read a project s", Main.elapsedTime - t0, "lag max ms", ~lags.asArray.maxItem * 1000)
})
)
