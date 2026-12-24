// Checks against the real SEQTRAK. Start its audio before running this (jambox-audio status).
// It moves the SEQTRAK's project name (only in the test project 4), CLAP track volume and master effect 4 for a moment and puts them back.
(
var x = Seqtrak.new, osc = SeqtrakOSC(x), t = x.table, silent = List.new, sent = List.new, out, index;
var client = osc.client(NetAddr("127.0.0.1", 9));
var settle = { while { x.pending > 0 } { 0.02.wait }; 0.05.wait };
client[\addr] = (sendMsg: { |self ... m| sent.add(m) });
x.onSilence = { |p| silent.add(p.path) };
{ try {
	MIDIClient.init(1, 1, verbose: false);
	index = MIDIClient.destinations.detectIndex { |d| (d.device + d.name).containsi("seqtrak") };
	if(index.isNil) { "No SEQTRAK".postln; 1.exit };
	MIDIClient.sources.do { |s| if((s.device + s.name).containsi("seqtrak")) { MIDIIn.connect(0, s) } };
	out = MIDIOut(0, MIDIClient.destinations[index].uid);
	SeqtrakMIDI(x, out);
	0.3.wait;

	[
		["/seqtrak/track/*/volume", "/seqtrak/track/*/pan", "/seqtrak/track/*/mute", "/seqtrak/live"],
		["/seqtrak/track/8/sound"], ["/seqtrak/track/8/element/1"], ["/seqtrak/track/1/sound"], ["/seqtrak/track/10/sound", "/seqtrak/dx"],
		["/seqtrak/track/11/sound", "/seqtrak/sampler"], ["/seqtrak/track/8/chord"], ["/seqtrak/audio_in", "/seqtrak/usb_in", "/seqtrak/scale"],
		["/seqtrak/project", "/seqtrak/reverb", "/seqtrak/delay", "/seqtrak/master_effect", "/seqtrak/master_eq", "/seqtrak/system"]
	].do { |page|
		var begin = Main.elapsedTime, list = page.collect { |p| t.under(p) }.flatten(1), odd;
		silent.clear; osc.watch(client, page); settle.value;
		odd = list.select { |p| var v = x.get(p); v.isNumber and: { p.isEffectType.not } and: { p.effectNumber == 0 } and: { v < p.value.min or: { v > p.value.max } } };
		"% : % values in % s, no answer: % %".format(page[0], list.count { |p| x.get(p).notNil }, (Main.elapsedTime - begin - 0.05).round(0.01), silent.size, silent.keep(6)).postln;
		if(odd.notEmpty) { "   outside the documented range: %".format(odd.keep(6).collect { |p| [p.path, x.get(p)] }).postln };
	};
	["/seqtrak/project/project_name", "/seqtrak/project/tempo", "/seqtrak/live/project", "/seqtrak/track/8/sound/name", "/seqtrak/track/8/element/1/wave_number",
	 "/seqtrak/track/8/element/1/filter_cutoff_frequency", "/seqtrak/reverb/type", "/seqtrak/reverb/parameter/1", "/seqtrak/track/5/pan", "/seqtrak/master_eq/frequency_1"]
	.do { |p| "   % = % (%) %".format(p, x.get(p), x.text(t.at(p)), if(t.at(p).effectNumber > 0) { x.name(t.at(p)) } { "" }).postln };

	// Write, and let the device say what it has.
	[["/seqtrak/project/project_name", "Superglue test"], ["/seqtrak/track/3/volume", 60], ["/seqtrak/master_effect/4/type", nil]].do { |test|
		var p = t.at(test[0]), old, siblings, new;
		osc.watch(client, [test[0]] ++ (p.siblings ? []).collect(_.path)); settle.value;
		old = x.get(p); if(p.isText and: { x.get("/seqtrak/live/project") != 3 }) { "not the test project, name left alone".postln; test[1] = old }; siblings = (p.siblings ? []).collect { |s| [s, x.get(s)] };
		new = test[1] ?? { t.slotTypes[p.slot].detect { |k| k != old and: { k != 0 } } };
		osc.set(client, test[0], new); settle.value; 0.9.wait; settle.value;
		"   %: % -> asked for %, device says % (%)".format(test[0], old, new, x.get(p), x.text(p)).postln;
		if(p.siblings.notNil) {
			p.siblings.copyRange(1, 4).do { |s| "      %: % (raw %)".format(x.name(s), x.text(s), x.get(s)).postln } };
		x.set(p, old); settle.value; 0.9.wait; settle.value;
		siblings.do { |s| if(s[1].notNil) { x.set(s[0], s[1]) } }; settle.value; 0.9.wait; settle.value;
		"   put back: % %".format(x.get(p) == old, siblings.reject { |s| x.get(s[0]) == s[1] }.collect { |s| [s[0].path, s[1], x.get(s[0])] }).postln;
	};
} { |e| e.reportError }; 0.exit }.fork(AppClock);
)
