// How much MIDI SuperCollider and Linux can take: messages go from its own output back to its own input, past all devices.
(
var got = 0, clocks = 0, out, msg = { |i| Int8Array.newFrom([16rF0, 16r7D, i >> 14 & 127, i >> 7 & 127, i & 127, 0, 0, 0, 0, 0, 16rF7]) };
{
	MIDIClient.init(1, 1, verbose: false); out = MIDIOut(0); out.latency = 0;
	"= client %".format(thisProcess.pid).postln; 4.wait;    // time for loop.sh to join its two ports
	MIDIIn.addFuncTo(\sysex, { got = got + 1 }); MIDIIn.addFuncTo(\sysrt, { clocks = clocks + 1 });
	0.3.wait; out.sysex(msg.(1)); 0.2.wait; "= joined: % arrived".format(got).postln;
	[100, 150, 200, 250, 300, 400].do { |n| got = 0; n.do { |i| out.sysex(msg.(i)) }; 0.5.wait; "= burst of %: % arrived".format(n, got).postln };
	// The program is busy for a while, and messages arrive at a steady rate meanwhile
	[1, 0.5].do { |gap| var t = Main.elapsedTime; got = 0; 1600.do { |i| out.sysex(msg.(i)); t = t + (gap / 1000); while { Main.elapsedTime < t } { 0.0002.wait } }; 0.5.wait; "= 1600 with gap % ms: % arrived".format(gap, got).postln };
	{ var t = 0, n = 200; got = 0; n.do { |i| var a = Main.elapsedTime, k = got; out.sysex(msg.(i)); while { got == k and: { Main.elapsedTime - a < 0.1 } } { 0.0005.wait }; t = t + Main.elapsedTime - a }; "= there and back % ms".format((t / n * 1000).round(0.01)).postln }.value;
	"= end".postln; 0.exit
}.fork(SystemClock)
)
