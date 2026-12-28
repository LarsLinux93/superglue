// The whole layer against a simulated SEQTRAK, with OSC over a real port.
(
var failed = 0, passed = 0, got = List.new, start = Main.elapsedTime;
var x = Seqtrak.new, sim = SeqtrakSimulator(x), osc = SeqtrakOSC(x);
var me = NetAddr("127.0.0.1", NetAddr.langPort), t = x.table;
var check = { |what, value, expected|
	if(value == expected) { passed = passed + 1 } { failed = failed + 1; "FAILED %: got %, expected %".format(what, value.asCompileString, expected.asCompileString).postln }
};
var last = { |path| var m = got.reverse.detect { |m| m[0] == path }; m !? { m[1] } };
var count = { |path| got.count { |m| m[0] == path } };
var settle = { while { x.pending > 0 } { 0.02.wait }; 0.05.wait };
// Everything this program sends comes back to the same port, so keep the traffic apart by hand:
// a second pair of eyes that records what a client is sent.
var client = osc.client(NetAddr("127.0.0.1", 9)), other = osc.client(NetAddr("127.0.0.1", 10));
var recorder = { |list| (sendMsg: { |self ... m| list.add([m[0].asSymbol] ++ m.drop(1)) }) };
var otherGot = List.new;
"table read in % s, % addresses".format((Main.elapsedTime - start).round(0.01), t.params.size).postln;
client[\addr] = recorder.(got); other[\addr] = recorder.(otherGot);

// AppClock: SystemClock would first catch up with the time that loading took.
{ try {
	var p, n;
	// Every address is unique, and every encoding survives a round trip at both ends and the middle.
	check.("unique addresses", t.params.collect(_.address).asSet.size, t.params.size);
	check.("round trips", t.params.count { |p|
		p.isText.not and: { [p.value.min, p.value.max, p.value.min + p.value.max div: 2].any { |v|
			var b = p.encode(v); p.decode(b) != v or: { b.size != p.size } or: { b.any { |z| z < 0 or: { z > 127 } } } } }
	}, 0);

	// Known messages, as used on the device.
	x.set("/seqtrak/track/6/volume", 77); settle.value;
	check.("volume message", sim.log[0].asArray, [0xF0, 0x43, 0x10, 0x7F, 0x1C, 0x0C, 0x30, 0x55, 0, 77, 0xF7]);
	check.("cutoff address", t.at("/seqtrak/track/8/element/2/filter_cutoff_frequency").addressBytes, [0x42, 0x17, 1]);
	check.("operator address", t.at("/seqtrak/dx/operator/3/level_output_level").addressBytes, [0x49, 0x29, 19]);
	check.("master effect address", t.at("/seqtrak/master_effect/1/type").addressBytes, [0x30, 0x43, 0]);
	check.("star", t.under("/seqtrak/track/*/volume").size, 11);
	check.("sampler has 7 elements", t.at("/seqtrak/track/11/element/8/pan"), nil);

	// A page: values, norm and text arrive; a page that was closed goes quiet.
	osc.watch(client, ["/seqtrak/track/*/volume", "/seqtrak/track/5/pan"]); settle.value;
	check.("page value", last.('/seqtrak/track/5/volume'), 0);
	check.("page text", last.('/seqtrak/track/5/pan/text'), "L63");
	n = got.size; osc.watch(client, ["/seqtrak/track/6/volume"]); settle.value;
	check.("next page", last.('/seqtrak/track/6/volume'), 77);
	got.clear; sim.turn("/seqtrak/track/5/volume", 9); 0.1.wait;
	check.("closed page is quiet", got.size, 0);

	// Moving a fader: only its text comes back, others see the value, the device gets the last one.
	osc.watch(other, ["/seqtrak/track/6/volume"]); settle.value; got.clear; otherGot.clear; sim.log.clear;
	100.do { |i| osc.set(client, "/seqtrak/track/6/volume/norm", i / 99) }; settle.value; 0.5.wait;
	check.("no echo", [count.('/seqtrak/track/6/volume'), count.('/seqtrak/track/6/volume/norm')], [0, 0]);
	check.("own text", last.('/seqtrak/track/6/volume/text'), "127");
	check.("others see it", otherGot.select { |m| m[0] == '/seqtrak/track/6/volume' }.last[1], 127);
	check.("few messages", sim.log.count { |b| b[2] == 16 } < 10, true);
	check.("read back", sim.log.count { |b| b[2] == 48 }, 1);
	check.("device value", sim.memory[t.at("/seqtrak/track/6/volume").address], [127]);

	// Turned on the device: SysEx, a knob and a new sound.
	got.clear; sim.turn("/seqtrak/track/6/volume", 50); 0.1.wait;
	check.("changed on the device", last.('/seqtrak/track/6/volume'), 50);
	x.control(5, 7, 33); check.("knob", last.('/seqtrak/track/6/volume'), 33);
	sim.memory[t.at("/seqtrak/track/6/volume").address] = [61]; x.program(5); 0.3.wait; settle.value;
	check.("read again after a new sound", last.('/seqtrak/track/6/volume'), 61);

	// Effects: names and ranges follow the type.
	osc.watch(client, ["/seqtrak/master_effect/1"]); settle.value; got.clear;
	osc.set(client, "/seqtrak/master_effect/1/type", 130); settle.value; 0.5.wait; settle.value;
	check.("type text", last.('/seqtrak/master_effect/1/type/text'), "SPX HALL");
	check.("parameter name", last.('/seqtrak/master_effect/1/parameter/1/name'), "Reverb Time");
	osc.set(client, "/seqtrak/master_effect/1/parameter/1/norm", 1.0);
	check.("parameter range", x.get("/seqtrak/master_effect/1/parameter/1"), 69);
	check.("type not for this slot", osc.set(client, "/seqtrak/master_effect/4/type", 130) !? { x.get("/seqtrak/master_effect/4/type") }, nil);

	// Bad input.
	settle.value; 0.4.wait; settle.value; got.clear; sim.log.clear;
	osc.set(client, "/seqtrak/track/6/volume", 500); check.("clipped", x.get("/seqtrak/track/6/volume"), 127);
	["text", 0/0, \x].do { |bad| osc.set(client, "/seqtrak/track/6/volume/norm", bad) };
	osc.set(client, "/seqtrak/system/speaker_master_volume", 5); osc.set(client, "/seqtrak/live/project", 5);
	osc.set(client, "/seqtrak/nothing", 5); osc.watch(client, ["/seqtrak", "x", 3]);
	check.("too much at once", last.('/seqtrak/error').notNil, true);
	settle.value; 0.4.wait;
	check.("only the volume was sent", sim.log.select { |b| b[2] == 16 }.collect { |b| b.copyRange(6, 9).asArray }.asArray, [[0x30, 0x55, 0, 127]]);
	x.sysex(Int8Array[1, 2]); x.sysex(Int8Array.newFrom([0xF0, 0x43, 0x10, 0x7F, 0x1C, 0x0C, 0x30, 0x55, 0, 0xF7]));

	// Text.
	osc.set(client, "/seqtrak/project/project_name", "Superglue 1"); settle.value; 0.9.wait; settle.value;
	check.("name on the device", t.at("/seqtrak/project/project_name").decode(sim.memory[t.at("/seqtrak/project/project_name").address]), "Superglue 1");

	x.forget([t.at("/seqtrak/project/project_name")]); x.read([t.at("/seqtrak/project/project_name")]); settle.value;
	check.("name read back", x.get("/seqtrak/project/project_name"), "Superglue 1");
	sim.memory[t.at("/seqtrak/track/8/sound/name").address] = [0, 65, 66, 67, 68, 69, 70, 71, 16r40, 0x33, 0, 0, 0, 0, 0, 0] ++ (0 ! 84);
	x.read([t.at("/seqtrak/track/8/sound/name")]); settle.value;
	check.("8-bit character", x.get("/seqtrak/track/8/sound/name").ascii.collect { |c| c & 255 }, [65, 66, 67, 68, 69, 70, 71, 0xB3]);

	// Another project on the device.
	osc.watch(client, ["/seqtrak/track/6/volume"]);
	x.read(t.under("/seqtrak/live")); settle.value; got.clear;
	sim.memory[t.at("/seqtrak/track/6/volume").address] = [88]; sim.turn("/seqtrak/live/project", 4); 0.5.wait; settle.value;
	check.("read again after a project change", last.('/seqtrak/track/6/volume'), 88);

	// A device that is gone doesn't block anything.
	sim.silent = true; n = 0; x.onSilence = { n = n + 1 }; x.read(t.under("/seqtrak/track/1").keep(20)); 
	0.1.wait; while { x.pending > 0 } { 0.05.wait }; check.("gives up", n, 20); sim.silent = false;

	// An error stops nothing for good.
	{
		var real = x.send, fail = { x.send = { |b| x.send = real; Error("a test: this message fails").throw } }, at = { |i, name = "volume"| t.at("/seqtrak/track/" ++ i ++ "/" ++ name) };
		var failures = 0, broken = false, watcher = { |p| if(broken) { broken = false; Error("a test: this watcher fails").throw }; false }, follower;
		sim.memory[at.(1).address] = [70]; x.forget([at.(1), at.(3)]); x.read([at.(1)]); settle.value;
		fail.value; x.set(at.(1), 50); 0.1.wait; x.set(at.(2), 40); 0.1.wait; check.("later writes", sim.memory[at.(2).address], [40]);
		x.read([at.(3)]); 0.7.wait; settle.value; check.("later reads", x.get(at.(3)).notNil, true);
		check.("what failed is as on the device", x.get(at.(1)), 70); sim.turn("/seqtrak/track/1/volume", 77); 0.1.wait; check.("and is heard again", x.get(at.(1)), 77);
		fail.value; try { x.setNow(at.(1), 33) }; 0.7.wait; settle.value; check.("the same without waiting in line", x.get(at.(1)), 77);
		fail.value; x.forget([at.(4)]); x.read([at.(4)]); 1.3.wait; check.("a question is asked again", x.get(at.(4)).notNil, true);
		x.watchers.add(watcher); broken = true; x.reload("/seqtrak/track/5", 0); 0.3.wait; settle.value; check.("looking through a project", x.pending, 0); x.watchers.remove(watcher);
		follower = { |object, what, p, raw| if(p === at.(1) and: { x.readingBack }) { failures = failures + 1; Error("a test: this follower fails").throw } };
		x.addDependant(follower); x.set(at.(1), 60); 0.1.wait; sim.memory[at.(1).address] = [61]; 0.7.wait; x.removeDependant(follower); check.("reading back", [failures, x.readingBack, x.get(at.(1))], [1, false, 61])
	}.value;

	// Real OSC through the network.
	me.sendMsg("/seqtrak/track/7/volume", 42); 0.2.wait;
	check.("over the network", x.get("/seqtrak/track/7/volume"), 42);
	n = List.new;
	OSCdef(\back, { |m| n.add(m) }, "/seqtrak/track/7/volume/norm");
	me.sendMsg("/seqtrak/watch", "/seqtrak/track/7/volume"); 0.2.wait;
	check.("answers over the network", n.collect { |m| m[1].round(0.001) }.asArray, [0.331]);

	// Started without the SEQTRAK: nothing is sent, as it would reach other devices. Plugged in later, its values are read.
	{
		var y = Seqtrak.new(t), s2 = SeqtrakSimulator(y), there = nil, notes = List.new, seen = List.new, m, volume = "/seqtrak/track/2/volume";
		var out = (uid: 0, sysex: { |self, bytes| seen.add(self.uid); s2.receive(bytes) },
			noteOn: { |self ... a| notes.add([self.uid] ++ a) }, noteOff: { |self ... a| notes.add([self.uid] ++ a) });
		y.watchers.add({ |p| p === t.at(volume) });
		s2.memory[t.at(volume).address] = [55];
		m = SeqtrakMIDI(y, out, { there });
		y.read([t.at(volume)]); m.note(1, 60, 99); 1.5.wait;
		check.("nothing is sent while away", [seen.size, notes.size, y.get(volume)], [0, 0, nil]);
		there = (uid: 77); s2.silent = true; 1.5.wait; s2.silent = false; 3.5.wait;    // it needs a moment to start
		check.("values after plugging in", y.get(volume), 55);
		m.note(1, 60, 99); m.note(1, 60, 0); check.("only to the SEQTRAK", [notes.asArray, seen.asSet.asArray], [[[77, 1, 60, 99], [77, 1, 60, 0]], [77]]);
		there = nil; 1.2.wait; seen.clear; y.set(volume, 60); 0.1.wait; check.("nothing after unplugging", seen.size, 0);
		s2.memory[t.at(volume).address] = [33]; there = (uid: 78); 3.5.wait;
		check.("new values and number", [y.get(volume), out[\uid]], [33, 78]);
		there = there ?? { (uid: 7) }; m.look; m.control(3, 107, 5); check.("echo of our own control", [m.isEcho(3, 107), m.isEcho(3, 108), m.isEcho(4, 107)], [true, false, false]); 0.3.wait; check.("later it is a knob", m.isEcho(3, 107), false);
		m.free
	}.value;

	"% passed, % failed (% s)".format(passed, failed, (Main.elapsedTime - start).round(0.1)).postln;
	failed.min(1).exit;
} { |e| e.reportError; 1.exit } }.fork(AppClock);
)
