// What holds superglue up while it reads a whole project? Prints pauses, how late the scheduler gets, and lost ticks. Writes to P1 of all
// tracks but the kick. To learn: something that repeats every 3 ms but works for 4 is never blocked for long, and still gets later and later.
(
(thisProcess.nowExecutingPath.dirname +/+ "common.scd").load;
~start.({
	var last, on = true, gaps = List.new, begin, x = ~x, timed, slow = List.new, now = { ((Main.elapsedTime - begin) * 1000).round.asInteger };
	timed = { |name, f| var t = Main.elapsedTime, r = f.value; t = Main.elapsedTime - t; if(t > 0.008) { slow.add([name, now.value, (t * 1000).round]) }; r };
	begin = Main.elapsedTime; timed.("under", { x.table.under("/seqtrak") }); 
	{ var list = x.table.under("/seqtrak"), wanted, gone;
		~say.("settings", list.size, "watched", list.count { |p| x.isWatched(p) }, "effect types", list.count(_.isEffectType));
		wanted = list.select { |p| p.isEffectType or: { x.isWatched(p) } };
		timed.("isWatched of all", { list.do { |p| x.isWatched(p) } });
		timed.("sort by urgency", { var parts = { List.new } ! 3; wanted.do { |p| parts[x.urgency(p)].add(p) }; parts.flat });
		timed.("copy of the values", { x.instVarAt(\values).copy });
		timed.("rebuild", { ~u.rebuild }) }.value;
	~settle.(20);
	{
		var round = { |name|
			var a = x.ticks, bpm = ~val.("project/tempo"), t;
			~clear.value; gaps.clear; last = begin = Main.elapsedTime; on = true;
			SystemClock.sched(0, { var n = Main.elapsedTime; if(n - last > 0.02) { gaps.add([((last - begin) * 1000).round, ((n - last) * 1000).round, x.pending]) }; last = n; if(on) { 0.002 } });
			x.reload("/seqtrak", 0); 0.1.wait; ~settle.(20); t = Main.elapsedTime - begin; on = false;
			~say.(name, "s", t, "ticks", x.ticks - a, "of", t * bpm * 24 / 60, "| gaps [at ms, ms, pending]:", gaps.asArray, "| lag95 ms", ~rank.(~lags.asArray, 0.95) * 1000, "max", ~lags.asArray.maxItem * 1000, "| watched", x.table.under("/seqtrak").count { |p| x.isWatched(p) }); 0.2.wait
		}, done = false;
		(2..11).do { |t| ~set.(~path.(t, "pattern_select"), 0); ~settle.(); 0.1.wait; ~write.(t, 0, 16, 16.collect { |i| if(t < 8) { [i, 60, 50, 0, 60] } { [i * 120 >> 7, i * 120 & 127, 0, 60, 50, 0, 0, 60] } }) };
		round.("stopped"); ~set.("project/tempo", 200); ~settle.(); ~set.("live/playing", 1); 1.wait; round.("playing at 200"); ~set.("live/playing", 0); 0.5.wait;
		~set.("project/tempo", 300); ~settle.(); ~set.("live/playing", 1); 1.wait; round.("playing at 300"); round.("again"); ~set.("live/playing", 0); 0.5.wait;
		~u.sections.storeAt(0, 0); round.("with a moment"); ~u.sections.launch(0); ~settle.(); 0.5.wait; round.("and launched");
		~u.states.save({ done = true }); ~until.({ done }, 20); round.("after a Save");
		~set.("live/playing", 1); 1.wait; round.("all of it, playing at 200"); ~set.("live/playing", 0); 0.5.wait; ~set.("project/tempo", 120); ~settle.()
	}.value;
	// The pieces of the same path
	begin = Main.elapsedTime; slow.clear;
	~say.("pieces", slow.asArray)
})
)
