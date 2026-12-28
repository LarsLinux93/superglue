// Writes down everything the stress tests may touch: all 66 patterns and all settings of a saved state. FILE says where.
// Run while the SEQTRAK is stopped. It only selects patterns for a moment.
(
(thisProcess.nowExecutingPath.dirname +/+ "common.scd").load;
~start.({
	var file = File("FILE".getenv, "w"), p = ~u.patterns, done = false, full = List.new;
	~say.("project", ~val.("live/project"), "playing", ~val.("live/playing"), "tempo", ~val.("project/tempo"), "name", ~val.("project/project_name"));
	if(~val.("live/playing") != 0) { ~say.("it plays: nothing done") } {
		(1..11).do { |t|
			var now = p.selected(t);
			6.do { |slot|
				var item; p.select(t, slot); item = p.read(t, slot);
				if(item.isNil) { ~say.("unread", t, slot) } { file.write("P\t%\t%\t%\t%\t%\n".format(t, slot, item[\length], item[\locks], item[\events].asCompileString.tr($\n, $ ))); if(item[\events].notEmpty) { full.add([t, slot + 1, item[\events].size, item[\locks]]) } }
			};
			p.select(t, now); file.write("S\t%\t%\n".format(t, now))
		};
		~say.("patterns with notes", full.asArray);
		~u.states.save({ |n| ~say.("settings", n); done = true }); ~until.({ done }, 40);
		~u.states.saves[0] !? { |s| [\types, \values].do { |k| s[k].keysValuesDo { |q, raw| file.write("%\t%\t%\n".format(if(k == \types) { "T" } { "V" }, q.path, raw)) } }; s[\names].do { |n, i| file.write("N\t%\t%\n".format(i + 1, n)) } }
	};
	file.close
})
)
