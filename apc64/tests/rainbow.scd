// A rainbow moves diagonally across the pads. The strips sway, and follow your finger in white while you touch them.
// Runs for 30 seconds or as long as SECONDS says. SIMULATE=1 runs without the device and prints what it would show.
(
var apc = APC64.new, simulate = "SIMULATE".getenv.notNil, seconds = ("SECONDS".getenv ? "30").asInteger, sim;
var rainbow = #[red, orange, yellow, lime, green, mint, teal, cyan, blue, purple, magenta, pink];
var touched = false ! 8, step = 0, end;
var idle = { |i| apc.set("strip/" ++ (i + 1) ++ "/light", [rainbow[i * 3 div: 2], \bar]) };
var react = { |object, what, path, values|
	var parts = path.asString.split($/), i = (parts[1] ? "0").asInteger - 1;
	if(parts[0] == "strip" and: { parts.last != "light" } and: { parts.last != "show" }) {
		if(parts.last == "touch") {
			touched[i] = values[0] > 0;
			if(touched[i]) { apc.set("strip/" ++ (i + 1) ++ "/light", [\white, \bar]) } {
				idle.(i);
				if(touched.includes(true).not) { apc.set("display/2", [""]) }
			}
		} {
			apc.set("strip/" ++ (i + 1) ++ "/show", values);
			apc.set("display/2", ["strip % %".format(i + 1, (values[0] * 100).round.asInteger)])
		}
	};
	if(path == 'connected') { "connected %".format(values[0]).postln }
};
{ try {
	apc.addDependant(react);
	if(simulate) { sim = APC64Simulator(apc); apc.check; 0.3.wait } {
		MIDIClient.init(1, 1, verbose: false);
		MIDIClient.sources.do { |s| if(s.device == "APC64") { MIDIIn.connect(0, s) } };
		APC64MIDI(apc)
	};
	apc.set("display/1", ["gay agenda"]); apc.set("display/light", [\magenta]);
	8.do(idle);
	end = Main.elapsedTime + seconds;
	while { Main.elapsedTime < end } {
		64.do { |n| apc.set("pad/" ++ (n + 1) ++ "/light", [rainbow.wrapAt((n % 8) + (n div: 8) - step)]) };
		8.do { |i| if(touched[i].not) { apc.set("strip/" ++ (i + 1) ++ "/show", [sin(step * 0.35 + (i * 0.8)) * 0.3 + 0.4]) } };
		if(simulate and: { step < 3 }) {
			sim.pads.clump(8).reverse.do(_.postln);
			sim.text.postln;
			apc.noteOn(0, 84, 127); apc.bend(2, 8192);
			[sim.text[1], apc.get("strip/3/light"), apc.get("strip/3/show")].postln;
			if(step == 2) { apc.noteOff(0, 84); [sim.text[1], apc.get("strip/3/light")].postln }
		};
		step = step + 1;
		0.12.wait
	}
} { |e| e.reportError }; 0.exit }.fork(AppClock);
)
