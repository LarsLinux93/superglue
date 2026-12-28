// Puts back what backup.scd wrote down (FILE). Only what differs is written. A pattern is only cleared if it was empty before.
// Run while the SEQTRAK is stopped, then run backup.scd again and compare both files.
(
(thisProcess.nowExecutingPath.dirname +/+ "common.scd").load;
~start.({
	var lines = File.readAllString("FILE".getenv).split($\n).reject(_.isEmpty).collect(_.split($\t)), p = ~u.patterns, bad = 0;
	var part = { |kind| lines.select { |l| l[0] == kind } }, put = { |kind|
		var list = part.(kind).collect { |l| [~x.table.at(l[1]), l[2].asInteger] }.reject { |a| a[0].isNil }, data = ~ask.(list.collect { |a| a[0].address }), changed = 0;
		list.do { |a, i| if(data[i].isNil or: { a[0].decode(data[i]) != a[1] }) { changed = changed + 1; ~x.sendRaw(16r10, a[0].address, a[0].encode(a[1])); 0.008.wait } }; 0.3.wait;
		data = ~ask.(list.collect { |a| a[0].address });
		~say.(kind, "settings", list.size, "were changed", changed, "still different", list.select { |a, i| data[i].isNil or: { a[0].decode(data[i]) != a[1] } }.collect { |a| a[0].path })
	};
	if(~val.("live/playing") != 0) { ~set.("live/playing", 0); ~settle.(); 0.5.wait };
	part.("P").do { |l|
		var t = l[1].asInteger, slot = l[2].asInteger, item;
		p.select(t, slot); item = p.read(t, slot);
		if(item.isNil or: { item[\events].asCompileString.tr($\n, $ ) != l[5] } or: { item[\length] != l[3].asInteger }) {
			if(l[5].select(_.isDecDigit).isEmpty) { ~write.(t, slot, l[3].asInteger, []); 0.05.wait; ~say.("cleared", t, "P" ++ (slot + 1)) } { bad = bad + 1; ~say.("NOT EMPTY BEFORE, left alone", t, slot + 1) }
		}
	};
	part.("S").do { |l| p.select(l[1].asInteger, l[2].asInteger) }; 0.3.wait;
	put.("T"); 0.5.wait; put.("V"); ~set.("project/tempo", 120); ~settle.(); ~say.("left alone", bad)
})
)
