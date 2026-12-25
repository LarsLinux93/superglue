// The whole layer against a simulated APC64, with the bytes that a real one was recorded with.
(
var passed = 0, failed = 0, apc = APC64.new, sim = APC64Simulator(apc), osc = APC64OSC(apc), got = List.new, n;
var me = NetAddr("127.0.0.1", NetAddr.langPort), client = osc.client(NetAddr("127.0.0.1", 9));
var check = { |what, value, expected|
	if(value == expected) { passed = passed + 1 } { failed = failed + 1; "FAILED %: got %, expected %".format(what, value.asCompileString, expected.asCompileString).postln }
};
var set = { |path ... values| apc.set(path, values, client) };
var last = { got.last !? { |m| [m[0].asString] ++ m.drop(1) } };
client[\addr] = (sendMsg: { |self ... m| got.add(m) });
{ try {
	check.("controls", apc.notes.size, 121);
	set.("pad/1/light", \red); check.("nothing is sent before it is there", sim.log.size, 0);
	apc.check; 0.3.wait;
	check.("DAW mode", [apc.connected, sim.daw, apc.get("view")], [true, true, [\session]]);
	check.("lights set earlier appear", sim.pads[0], 5);

	osc.watch(client, ["/apc64"]); check.("first look", got.collect { |m| m[0].asString }.asArray.sort,
		["/apc64/connected", "/apc64/display/show", "/apc64/drums", "/apc64/pad/1/light", "/apc64/view"]);
	// Input
	[
		[{ apc.noteOn(6, 8, 127) }, ["/apc64/pad/9", 127]], [{ apc.noteOff(6, 8) }, ["/apc64/pad/9", 0]],
		[{ apc.noteOn(0, 16r40, 127) }, ["/apc64/track_control/1", 127]], [{ apc.noteOn(0, 16r6B, 127) }, ["/apc64/track/8", 127]],
		[{ apc.noteOn(0, 16r77, 127) }, ["/apc64/scene/8", 127]], [{ apc.noteOn(0, 16r5E, 127) }, ["/apc64/button/down", 127]],
		[{ apc.noteOn(0, 91, 127) }, ["/apc64/button/play", 127]], [{ apc.noteOn(0, 120, 127) }, ["/apc64/button/shift", 127]],
		[{ apc.noteOn(0, 126, 127) }, ["/apc64/button/strips_off", 127]], [{ apc.noteOn(0, 82, 127) }, ["/apc64/strip/1/touch", 127]],
		[{ apc.bend(7, 16383) }, ["/apc64/strip/8", 1.0]], [{ apc.control(0, 90, 127) }, ["/apc64/encoder", -1]],
		[{ apc.control(0, 90, 1) }, ["/apc64/encoder", 1]], [{ apc.playedNote(\notes, 0, 60, 33) }, ["/apc64/notes", 60, 33, 1]]
	].do { |t| t[0].value; check.("input", last.value, t[1]) };
	got.clear; apc.noteOn(0, 8, 127); check.("pads only on channel 7", got.size, 0);

	// Output: exact bytes
	[
		[["pad/1/light", 21], [16r96, 0, 21]], [["pad/64/light", \blue, \pulse4], [16r99, 63, 45]], [["pad/64/light", 0], [16r90, 63, 0]],
		[["track/2/light", 13, 6], [16r96, 101, 13]], [["button/play/light", 1, \blink4], [16r9E, 91, 1]], [["scene/1/light", 99], [16r96, 112, 1]],
		[["strip/3/show", 1], [16rE2, 127, 127]], [["display/light", \white], [16rB0, 16r59, 3]],
		[["display/1", "Cutoff 87"], [16rF0, 16r47, 0, 16r53, 16r10, 0, 11, 0] ++ "Cutoff 87".ascii ++ [0, 16rF7]],
		[["view", \note], [16rF0, 16r47, 0, 16r53, 16r19, 0, 1, 2, 16rF7]]
	].do { |t| sim.log.clear; check.("accepted " ++ t[0][0], set.(*t[0]), true); check.("bytes " ++ t[0][0], sim.log.last, t[1]) };
	sim.log.clear; set.("strip/3/light", \green, \bipolar);
	check.("strip light", sim.log.asArray, [[16rB0, 16r72, 21], [16rB0, 16r6A, 3], [16rE2, 127, 127]]);
	sim.log.clear; set.("strip/3/light", \green, \bipolar); check.("no change, no message", sim.log.size, 0);

	// The view changes on the device: it forgets its pads.
	set.("pad/1/light", \red); sim.pressView(0); check.("forgot", sim.pads[0], 0); 0.3.wait; check.("drawn again", sim.pads[0], 5);

	// Pressing through OSC looks like the real thing to others, but isn't sent back.
	got.clear; set.("pad/3", 100); check.("own press", [got.size, apc.get("pad/3")], [0, [100]]);
	sim.log.clear;
	check.("bad input", [["pad/65", 1], ["pad/0/light", 1], ["pad/1/light", \nocolor], ["pad/1/light", 5, \nothing], ["strip/9", 0.5], ["strip/1x", 0.5],
		["strip/1", 0/0], ["view", \project], ["connected", 0], ["display/3", "x"], ["", 1], ["pad/1", "x"], ["pad/1/light"], ["button/light", 3], ["strip/1/light/x", 1]]
		.select { |a| set.(*a) }, []);
	check.("nothing sent", sim.log.size, 0);
	set.("display/2", "far too long for the display"); check.("shortened", sim.text[1], "far too long f");

	// Unplugged and back.
	sim.present = false; 5.do { apc.check }; check.("gone", apc.connected, false);
	sim.present = true; sim.pressView(9); apc.check; 0.3.wait; check.("back with its lights", [apc.connected, sim.pads[0], sim.text[1]], [true, 5, "far too long f"]);

	// Real OSC
	n = List.new; OSCdef(\back, { |m| n.add(m[1]) }, "/apc64/pad/7");
	me.sendMsg("/apc64/watch", "/apc64/pad/7"); 0.1.wait; apc.noteOn(6, 6, 127); 0.1.wait; check.("over the network", n.includes(127), true);
	me.sendMsg("/apc64/pad/2/light", "green", "full"); 0.1.wait; check.("light over the network", sim.pads[1], 21);

	apc.set("display/show", [0]); apc.set("display/1", ["Hidden"]);
	check.("the APC64's own menus", [sim.daw, sim.text[0] == "Hidden"], [false, false]);
	apc.set("display/show", [1]); check.("text again", [sim.daw, sim.text[0]], [true, "Hidden"]);
	apc.release; check.("released", [sim.daw, sim.pads.sum, apc.connected, sim.text[0]], [false, 0, false, "   "]);
	sim.pads[40] = 5; apc.check; 0.3.wait; check.("old lights are cleared, ours come back", [sim.pads[40], sim.pads[1]], [0, 21]);
	"% passed, % failed".format(passed, failed).postln; failed.min(1).exit
} { |e| e.reportError; 1.exit } }.fork(AppClock);
)
