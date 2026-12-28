// Who wins in the sound: automation in the pattern, or superglue? TRACK and CC choose the setting (10 pan, 74 filter, 7 volume).
// The pattern holds LOW on step 1 and HIGH on step 9. Prints the time of every step, for sound.py.
(
(thisProcess.nowExecutingPath.dirname +/+ "common.scd").load;
~start.({
	var t = "TRACK".getenv.asInteger, cc = "CC".getenv.asInteger, low = ("LOW".getenv ? "0").asInteger, high = ("HIGH".getenv ? "127").asInteger;
	var p = ~x.table.at(~x.table.control(t - 1, cc)[1].asString), mutes = (1..11).reject(_ == t).collect { |i| ~at.(~path.(i, "mute")) }, was, old = ~x.onTick, name = "-", on = false;
	var play = { |locks| ~write.(t, 0, 16, if(t < 8) { 16.collect { |s| [s, 60, 100, 0, 60] } ++ locks.collect { |l| [\lock, l[0], cc, l[1]] } } {
		16.collect { |s| [s * 120 >> 7, s * 120 & 127, 0, 60, 100, 0, 0, 60] } ++ locks.collect { |l| [l[0] * 120 >> 7, l[0] * 120 & 127, 1, cc, l[1], 0, 0, 0] } }); 0.05.wait };
	var bar = { |n| var at = (~x.ticks div: 96 + n) * 96; ~until.({ ~x.ticks >= at }, 10) }, mid = { ~until.({ ~x.ticks % 96 == 27 }) };
	~set.("live/playing", 0); ~set.("project/tempo", 120); ~set.(~path.(t, "pattern_select"), 0); mutes.do { |m| ~x.set(m, 125) }; ~x.read([p]); ~settle.(); was = ~x.get(p); ~x.set(p, 64); ~settle.(); 0.4.wait;
	~x.onTick = { |c| old.value(c); if(on and: { c % 6 == 0 }) { "= STEP % % % %".format((Date.getDate.rawSeconds).asStringPrec(16), c div: 6 % 16, name, ~x.get(p)).postln } };
	play.([]); ~set.("live/playing", 1); 0.6.wait; on = true;
	name = "none"; bar.(2);
	play.([[0, low], [8, high]]); if(t > 7) { ~say.("stored", ~ask.((0..17).collect { |i| (16r750000 + (t - 8 << 12)) | i }).select { |d| d.notNil and: { d.size > 2 } and: { d[2] > 0 } }) };
	~set.("live/playing", 0); 0.4.wait; name = "automated"; ~set.("live/playing", 1); 0.3.wait; bar.(3);
	name = "superglue_sets_90_at_step5"; mid.value; ~x.set(p, 90); bar.(3);
	name = "held_at_30_from_step5"; mid.value; ~u.layers.hold(p, \stress, 30); bar.(3);
	name = "let_go_at_step5"; mid.value; ~u.layers.release(p, \stress); bar.(3);
	on = false; ~set.("live/playing", 0); 0.4.wait; ~say.("asked after stopping", ~ask.([p.address])[0]); ~x.set(p, was); mutes.do { |m| ~x.set(m, 0) }; ~settle.()
})
)
