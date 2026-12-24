// Shows a test picture on the real APC64 and prints everything you touch, for 30 seconds or as long as SECONDS says.
(
var apc = APC64.new, midi, seconds = ("SECONDS".getenv ? "30").asInteger;
var watcher = { |object, what, path, values| if(path.asString.contains("light").not) { "%  %".format(path, values.join(" ")).postln } };
{ try {
	MIDIClient.init(1, 1, verbose: false);
	MIDIClient.sources.do { |s| if(s.device == "APC64") { MIDIIn.connect(0, s) } };
	midi = APC64MIDI(apc); apc.addDependant(watcher);
	// Rows from the bottom: colours, brightness, pulse and blink speeds, then dark.
	#[red, orange, yellow, green, cyan, blue, purple, white].do { |c, i| apc.set("pad/" ++ (i + 1) ++ "/light", [c]) };
	16.do { |i| apc.set("pad/" ++ (i + 9) ++ "/light", [\green, i]) };
	8.do { |i|
		apc.set("track/" ++ (i + 1) ++ "/light", [\blue]); apc.set("track_control/" ++ (i + 1) ++ "/light", [\orange]);
		apc.set("scene/" ++ (i + 1) ++ "/light", [1, i]);
		apc.set("strip/" ++ (i + 1) ++ "/light", [\cyan, 1 + (i % 4)]); apc.set("strip/" ++ (i + 1) ++ "/show", [i / 7])
	};
	#[play, rec, stop].do { |b| apc.set("button/" ++ b ++ "/light", [1, \pulse4]) };
	apc.set("display/1", ["superglue"]); apc.set("display/2", ["touch anything"]); apc.set("display/light", [\blue]);
	if("VIEWS".getenv.notNil) { 1.5.wait; #[note, session].do { |v| apc.set("view", [v]); 1.wait } };
	seconds.wait;
} { |e| e.reportError }; 0.exit }.fork(AppClock);
)
