// What the APC64's controls mean: patterns on the pads, track buttons, and strips with several pages.
// The lights show what the SEQTRAK says, not what was pressed.
Surface {
	classvar <tracks, <strips, <effectB = "insertion_b/parameter/1", <>shortest = 0.3, <>padColumns;
	var <seqtrak, <apc, <>notes;
	var <page = 0, <track = 1, <mode = \volume, <modePage = 0;
	var <shown, shownSet, last, position, touched, held, hits, labelTime = 0, watcher, turned = false, <taps, throws, thrown, <repeat;
	var <row = \mute, rowHeld, soloBefore = 0;

	*initClass {
		// Red is reserved for recording and deleting.
		tracks = [
			[\KICK, \orange], [\SNARE, \yellow], [\CLAP, \lime], [\HAT1, \green], [\HAT2, \mint], [\PERC1, \teal],
			[\PERC2, \cyan], [\SYNTH1, \blue], [\SYNTH2, \purple], [\DX, \magenta], [\SAMPLER, \pink]
		];
		// What the 16 drum pads change, one column each, from the bottom to the top. Above 0: that part of the way from
		// the normal value to the maximum. Below 0: to the minimum.
		padColumns = [
			["aeg_decay_time", [0, -0.1, -0.2, -0.3]],
			["reverb_send", [0.15, 0.25, 0.37, 0.5]],
			["variation_send", [0.07, 0.13, 0.22, 0.35]],
			["filter_cutoff_frequency", [-0.27, -0.34, -0.41, -0.48]]
		];
		// Per track kind and page: a title, then [name, path below sound] for each strip. nil: not used.
		strips = IdentityDictionary[
			\eq -> ["EQ", ["Low gain", "3bandeq_low_gain"], ["Low freq", "3bandeq_low_frequency"],
				["Mid gain", "3bandeq_mid_gain"], ["Mid freq", "3bandeq_mid_frequency"],
				["High gain", "3bandeq_high_gain"], ["High freq", "3bandeq_high_frequency"],
				["LP-HP filter", effectB], ["LP-HP reso", "insertion_b/parameter/2"]],
			\eqDX -> ["EQ", ["Low gain", "2bandeq_low_gain"], ["Low freq", "2bandeq_low_frequency"], nil, nil,
				["High gain", "2bandeq_high_gain"], ["High freq", "2bandeq_high_frequency"],
				["LP-HP filter", effectB], ["LP-HP reso", "insertion_b/parameter/2"]],
			\sound -> ["Sound", ["Attack", "aeg_attack_time"], ["Decay", "aeg_decay_time"],
				["Cutoff", "filter_cutoff_frequency"], ["Resonance", "filter_resonance_width"],
				["LFO", "lfo/box1_depth"], ["LFO speed", "lfo/speed"], nil, nil],
			\drum -> ["More sound", ["Pitch", "note_shift"], ["Release", "aeg_release_time"], nil, nil, nil, nil, nil, nil],
			\synth -> ["More sound", ["Pitch", "note_shift"], ["Release", "aeg_release_time"],
				["Sustain", "aeg_sustain_level"], ["Glide", "portamento_time"],
				["Filter env", "feg_depth"], ["Filter decay", "feg_decay_time"], nil, nil],
			\dx -> ["More sound", ["Pitch", "note_shift"], ["Release", "aeg_release_time"],
				["Mod amount", "mod_amount_offset"], ["Feedback", "feedback_offset"],
				["Freq ratio", "freq_ratio_offset"], ["Glide", "portamento_time"], nil, nil],
			\sampler -> ["More sound", ["Pitch", "note_shift"], ["Release", "aeg_release_time"],
				["Sustain", "aeg_sustain_level"], nil, ["Filter env", "feg_depth"], ["Filter decay", "feg_decay_time"], nil, nil]
		]
	}

	// notes: a function that plays a note: channel from 0, note, velocity (0 = off)
	*new { |seqtrak, apc, notes| ^super.newCopyArgs(seqtrak, apc, notes).init }

	init {
		shown = nil ! 8; shownSet = IdentitySet.new; last = nil ! 8; position = nil ! 8; touched = false ! 8;
		held = IdentityDictionary.new; hits = IdentityDictionary.new; taps = List.new;
		rowHeld = List.new;
		throws = IdentityDictionary.new; thrown = IdentityDictionary.new;
		repeat = NoteRepeat({ |t, note, velocity|
			if(velocity > 0 and: { thrown[t].notNil }) { thrown[t] = Main.elapsedTime };
			notes.value(t - 1, note, velocity)
		}, { seqtrak.get(this.transport[0]) == 1 });
		seqtrak.onTick = { |count| repeat.tick(count) };
		watcher = { |p| shownSet.includes(p) };
		seqtrak.watchers.add(watcher);
		seqtrak.addDependant(this); apc.addDependant(this);
		this.rebuild; this.drawAll
	}

	free { seqtrak.onTick = nil; seqtrak.watchers.remove(watcher); seqtrak.removeDependant(this); apc.removeDependant(this) }

	// The track in a column from 0, or nil.
	trackAt { |column| ^if(page == 0) { if(column < 7) { column + 1 } } { if(column < 4) { column + 8 } } }
	columnOf { |t| var c = if(page == 0) { t - 1 } { t - 8 }; ^if(this.trackAt(c) == t and: { c >= 0 }) { c } }
	transport { ^["live/playing", "live/recording", "project/tempo"].collect { |p| seqtrak.table.at("/seqtrak/" ++ p) } }
	solo { ^seqtrak.table.at("/seqtrak/project/solo_track") }
	param { |t, path| ^seqtrak.table.at("/seqtrak/track/" ++ t ++ "/" ++ path) }
	padParams { |t| ^padColumns.collect { |c| this.param(t, "sound/" ++ c[0]) } }
	name { ^tracks[track - 1][0].asString }

	kind { ^case { track < 8 } { \drum } { track < 10 } { \synth } { track == 10 } { \dx } { \sampler } }

	// --- which strip controls what ---

	mixer { |title, path|
		^[title] ++ 8.collect { |c| this.trackAt(c) !? { |t| [tracks[t - 1][0] ++ " " ++ title, this.param(t, path)] } }
	}

	soundPage { |key|
		^strips[key].collect { |s, i|
			if(i == 0 or: { s.isNil }) { s } {
				var path = s[1];
				if(path == "lfo/speed" and: { seqtrak.get(this.param(track, "sound/lfo/tempo_sync")) == 1 }) { path = "lfo/tempo_speed" };
				[s[0], this.param(track, "sound/" ++ path)]
			}
		}
	}

	// The settings of the loaded insert effect, with dry/wet always on strip 8 of the first page.
	insertPages {
		var used = (1..24).collect { |n| this.param(track, "sound/insertion_a/parameter/" ++ n) }
			.select { |p| p.notNil and: { seqtrak.name(p).notEmpty } }.collect { |p| [seqtrak.name(p), p] };
		var mix = used.detect { |u| u[0].containsi("dry/wet") or: { u[0] == "Mix" } };
		var type = seqtrak.text(this.param(track, "sound/insertion_a/type")) ? "Insert";
		if(mix.notNil) {
			used.remove(mix);
			used = used.keep(7) ++ (nil ! (7 - used.size).max(0)) ++ [mix] ++ used.drop(7)
		};
		if(used.isEmpty) { ^[[type] ++ (nil ! 8)] };
		^used.clump(8).collect { |u| [type] ++ u.extend(8, nil) }
	}

	pages {
		^switch(mode,
			\volume, { [this.mixer("volume", "volume")] },
			\pan, { [this.mixer("pan", "pan")] },
			\sends, { [this.mixer("reverb", "sound/reverb_send"), this.mixer("delay", "sound/variation_send")] },
			\channel, { [this.soundPage(if(track == 10) { \eqDX } { \eq })] ++ this.insertPages },
			\device, { [this.soundPage(\sound), this.soundPage(this.kind)] },
			{ [["Strips off"] ++ (nil ! 8)] }
		)
	}

	rebuild {
		var pages = this.pages, content, extra;
		modePage = modePage.clip(0, pages.size - 1);
		content = pages[modePage];
		if(content[1..].collect { |s| s !? { s[1] } } != shown.collect { |s| s !? { s[1] } }) { position.fill(nil) };
		shown = content[1..];
		this.drawTitle(content[0]);
		// These decide which settings there are, or what they are called.
		extra = switch(mode,
			\channel, { ["insertion_a/type", "insertion_b/type"] },
			\device, { ["lfo/tempo_sync", "lfo/box1_destination"] },
			{ [] }
		).collect { |path| this.param(track, "sound/" ++ path) };
		if(track < 8) { extra = extra ++ this.padParams(track) };    // the drum pads need them at once
		shownSet = IdentitySet.newFrom(
			(1..11).collect { |t| [this.param(t, "pattern_select"), this.param(t, "mute")] }.flat ++ [this.solo] ++ this.transport ++ extra ++ shown.reject(_.isNil).collect(_[1])
		);
		seqtrak.read(shownSet.asArray);
		8.do { |i| this.drawStrip(i) }
	}

	isExtra { |p| ^p.isEffectType or: { p.path.asString.endsWith("tempo_sync") } or: { p.path.asString.endsWith("box1_destination") } }

	// --- lights and display ---

	drawAll {
		8.do { |c| this.drawColumn(c) };
		this.drawTracks; this.drawButtons; this.drawTransport; this.drawRow
	}

	color { |t| ^tracks[t - 1][1] }

	drumView { ^apc.get('view') == [\drum] }
	// In the other views the APC64 lights the pads itself.
	ourPads { ^#[session, drum].includes((apc.get('view') ? [\session])[0]) }
	// In the drum view the 16 pads at the bottom left play a drum, at its original pitch (60).
	// The first one plays it as it is, for the others see padColumns.
	// On the sampler track the first seven play its seven samples, which are on the notes from 60.
	drumNote { |n|
		var i = n div: 8 * 4 + (n % 8);
		if(n >= 32 or: { n % 8 > 3 }) { ^nil };
		^if(track == 11) { if(i < 7) { 60 + i } } { 60 }
	}

	// The 16 pads next to them choose how fast a held drum repeats: ticks per note, or nil.
	rateAt { |n| ^if(n < 32 and: { n % 8 > 3 }) { NoteRepeat.rates[n div: 8][n % 8 - 4] } }

	// Pattern 1 is at the top. The two lowest rows are free.
	drawColumn { |column|
		var t = this.trackAt(column), now = t !? { seqtrak.get(this.param(t, "pattern_select")) };
		if(this.ourPads.not) { ^this };
		if(this.drumView) {
			8.do { |row|
				var n = row * 8 + column, rate = this.rateAt(n);
				apc.set("pad/" ++ (n + 1) ++ "/light", case
					{ this.drumNote(n).notNil } { [this.color(track), if(n == 0 or: { track == 11 }) { \full } { #[dim25, dim50, dim60, dim75][row] }] }
					{ rate.notNil } { [\white, if(rate == repeat.rate) { \full } { \dim10 }] }
					{ [\off] })
			};
			^this
		};
		8.do { |row|
			apc.set("pad/" ++ (7 - row * 8 + column + 1) ++ "/light",
				if(t.isNil or: { row > 5 }) { [\off] } { [this.color(t), if(row == now) { \full } { \dim10 }] })
		}
	}

	drawTracks {
		apc.set("drums", [if(track < 8 or: { track == 11 }) { 1 } { 0 }]);
		apc.set("display/light", [this.color(track)]);    // also the root notes in Note view
		8.do { |c|
			var t = this.trackAt(c);
			apc.set("track/" ++ (c + 1) ++ "/light", if(t.isNil) { [\off] } { [this.color(t), if(t == track) { \full } { \dim10 }] })
		}
	}

	drawButtons {
		#[volume, pan, sends, channel, device, off].do { |m|
			apc.set("button/" ++ if(m == \off) { "strips_off" } { m } ++ "/light", [1, if(m == mode) { \full } { \dim10 }])
		};
		apc.set("button/left/light", [if(page == 1) { 1 } { 0 }]);
		apc.set("button/right/light", [if(page == 0) { 1 } { 0 }])
	}

	// The row under the pads: bright tracks can be heard (Mute), or the bright track is alone (Solo).
	drawRow {
		var solo = seqtrak.get(this.solo) ? 0;
		8.do { |c|
			var t = this.trackAt(c), bright;
			bright = t !? { if(row == \mute) { (seqtrak.get(this.param(t, "mute")) ? 0) == 0 } { solo == t } };
			apc.set("track_control/" ++ (c + 1) ++ "/light", if(t.isNil) { [\off] } { [this.color(t), if(bright) { \full } { \dim10 }] })
		};
		apc.set("button/mute/light", [1, if(row == \mute) { \full } { \dim10 }]);
		// It moves while a track is alone, so that isn't forgotten on the other page or row.
		apc.set("button/solo/light", [1, case { solo > 0 } { \pulse4 } { row == \solo } { \full } { \dim10 }])
	}

	drawTransport {
		var on = this.transport.collect { |p| seqtrak.get(p) == 1 };
		apc.set("button/play/light", [1, if(on[0]) { \full } { \dim10 }]);
		apc.set("button/rec/light", [1, if(on[1]) { \full } { \dim10 }]);
		apc.set("button/stop/light", [1, \dim10]);
		apc.set("button/tempo/light", [1, \dim10])
	}

	isCentred { |p|
		var v = seqtrak.valueOf(p);
		if(v.isNil or: { p.isEffectType }) { ^false };
		if(p.path.asString.endsWith(effectB)) { ^true };
		^v.kind == \pan or: { v.text(v.min).beginsWith("-") and: { v.text(v.max).asFloat > 0 } }
	}

	drawStrip { |i|
		var s = shown[i], path = "strip/" ++ (i + 1), norm;
		norm = s !? { seqtrak.norm(s[1]) };
		if(norm.isNil) { apc.set(path ++ "/light", [\off]); ^this };
		apc.set(path ++ "/show", [norm]);
		apc.set(path ++ "/light", [this.color(if(#[channel, device].includes(mode)) { track } { this.trackAt(i) }),
			if(this.isCentred(s[1])) { \bipolar } { \bar }])
	}

	write { |line1, line2|
		labelTime = Main.elapsedTime;
		apc.set("display/1", [line1]); apc.set("display/2", [line2]); apc.set("display/show", [1])
	}

	// In its own views the APC64 needs the display for its settings, so only an answer to a button belongs there.
	drawTitle { |title, answer = false|
		if(touched.includes(true).not and: { answer or: { apc.ownView.not } }) {
			this.write(if(#[channel, device].includes(mode)) { this.name } { if(page == 0) { "DRUMS" } { "OTHER" } }, title)
		}
	}

	// The display has 14 characters.
	shorten { |name|
		[["Cutoff Frequency", "Cutoff"], ["Frequency", "Freq"], [" (*)", ""], [" Balance", ""], ["Side Chain", "SC"],
			["Noise Gate", "Gate"], ["Output", "Out"], ["Input", "In"], ["Feedback", "Fb"], ["Threshold", "Thresh"]]
		.do { |r| if(name.size > 14 or: { r[0].contains("(") } or: { r[0].contains("Bal") }) { name = name.replace(r[0], r[1]) } };
		^name
	}

	// The value as the SEQTRAK means it.
	valueText { |p|
		var text;
		if(p.path.asString.endsWith(effectB)) {
			var n = seqtrak.norm(p) * 2 - 1;
			^if(n.abs < 0.004) { "open" } { if(n < 0) { "low-pass " } { "high-pass " } ++ (n.abs * 100).round.max(1).asInteger ++ "%" }
		};
		text = (seqtrak.text(p) ? "").replace("k Hz", " kHz");
		// Yamaha's effect tables leave out this unit.
		if(p.effectNumber > 0 and: { text.notEmpty } and: { text.contains("Hz").not } and: { text[0].isDecDigit }) {
			var name = seqtrak.name(p);
			if(name.contains("Frequency")) { text = if(text.last == $k) { text.drop(-1) ++ " kHz" } { text ++ " Hz" } }
		};
		^text
	}

	showValue { |i|
		var s = shown[i], name;
		if(s.isNil or: { seqtrak.norm(s[1]).isNil }) { ^this };
		name = s[0];
		if(name == "LFO") {
			// Every sound has its own target.
			name = "LFO>" ++ (seqtrak.text(this.param(track, "sound/lfo/box1_destination")) ? "").replace("Element ", "")
				.replace("Insertion Effect A Parameter", "Insert")
		};
		name = this.shorten(name);
		this.write(name, this.valueText(s[1]))
	}

	// Leave a value readable for a moment, then show the title or the APC64's own menus.
	titleLater {
		var time = labelTime = Main.elapsedTime;
		SystemClock.sched(1.5, {
			if(time == labelTime) { this.rest };
			nil
		})
	}

	rest {
		if(touched.includes(true).not) {
			if(apc.ownView) { apc.set("display/show", [0]) } { this.drawTitle(this.pages[modePage][0]) }
		}
	}

	// --- input ---

	selectTrack { |t|
		if(t.notNil and: { t != track }) {
			track = t;
			this.drawTracks; this.rebuild;
			if(this.drumView) { 8.do { |c| this.drawColumn(c) } }
		}
	}

	selectPage { |n|
		if(n != page) {
			page = n;
			track = this.trackAt(0);
			this.drawAll; this.rebuild
		}
	}

	// The same button again shows the next page.
	selectMode { |m|
		if(m == mode) { modePage = modePage + 1 % this.pages.size } { mode = m; modePage = 0 };
		this.drawButtons; this.rebuild;
		if(apc.ownView) { this.drawTitle(this.pages[modePage][0], true); this.titleLater }
	}

	// A tap switches a track, holding the button does so only for that time. The SEQTRAK has one solo track at most.
	rowPress { |column|
		var t = this.trackAt(column), p, before;
		if(t.isNil) { ^this };
		p = if(row == \mute) { this.param(t, "mute") } { this.solo };
		before = seqtrak.get(p);
		if(before.isNil) { ^this };
		if(row == \solo and: { rowHeld.any { |h| h[\param] === p }.not }) { soloBefore = before };
		rowHeld.add((column: column, track: t, param: p, before: before, time: Main.elapsedTime));
		seqtrak.set(p, if(row == \mute) { if(before == 0) { 125 } { 0 } } { if(before == t) { 0 } { t } }, this);
		this.drawRow
	}

	rowRelease { |column|
		var h = rowHeld.detect { |h| h[\column] == column }, other;
		if(h.isNil) { ^this };
		rowHeld.remove(h);
		if(Main.elapsedTime - h[\time] < NoteRepeat.tap) { soloBefore = seqtrak.get(this.solo) ? 0; ^this };
		if(h[\param] === this.solo) {
			other = rowHeld.reverse.detect { |o| o[\param] === this.solo };
			seqtrak.set(this.solo, other !? { other[\track] } ? soloBefore, this)
		} { seqtrak.set(h[\param], h[\before], this) };
		this.drawRow
	}

	play { |on| seqtrak.set(this.transport[0], on.binaryValue, this) }

	// The SEQTRAK only accepts this while it plays, so start it first.
	record {
		var p = this.transport;
		if(seqtrak.get(p[0]) == 1) { seqtrak.set(p[1], 1 - (seqtrak.get(p[1]) ? 0), this) } {
			this.play(true);
			SystemClock.sched(0.05, { seqtrak.set(p[1], 1, this); nil })
		}
	}

	// Hold Tempo and turn the encoder, or tap it at least four times.
	tempoButton { |on|
		var now = Main.elapsedTime;
		if(on) {
			turned = false;
			if(taps.notEmpty and: { now - taps.last > 2 }) { taps.clear };
			taps.add(now);
			if(taps.size > 8) { taps.removeAt(0) };
			if(taps.size >= 4) { this.setTempo(60 * (taps.size - 1) / (now - taps.first)) } { this.showTempo }
		} { if(turned) { taps.clear }; this.titleLater }
	}

	turn { |steps|
		var tempo = seqtrak.get(this.transport[2]);
		if(apc.get('button/tempo') == [127] and: { tempo.notNil }) { turned = true; this.setTempo(tempo + steps) }
	}

	setTempo { |bpm| seqtrak.set(this.transport[2], bpm, this); this.showTempo }
	showTempo { this.write("Tempo", seqtrak.text(this.transport[2]) ? "") }

	// Moves the value from where it is. Shift makes it finer.
	slide { |i, finger|
		var s = shown[i], before = last[i];
		last[i] = finger;
		if(s.isNil or: { touched[i].not }) { ^this };
		if(position[i].isNil) { position[i] = seqtrak.norm(s[1]); ^this };
		if(before.isNil) { ^this };
		position[i] = (position[i] + (finger - before * if(apc.get('button/shift') == [127]) { 0.2 } { 1 })).clip(0.0, 1.0);
		seqtrak.setNorm(s[1], position[i], this);
		if(throws[s[1]].notNil) { throws[s[1]] = seqtrak.get(s[1]) ! 2 };
		this.showValue(i)
	}

	touch { |i, on|
		touched[i] = on; last[i] = nil; position[i] = nil;
		if(on) { shown[i] !? { |s| position[i] = seqtrak.norm(s[1]) }; this.showValue(i) } { this.titleLater }
	}

	// A held note ends on the track where it began.
	playNote { |note, velocity|
		if(velocity > 0) { held[note] !? { |t| notes.value(t - 1, note, 0) }; held[note] = track };
		held[note] !? { |t| notes.value(t - 1, note, velocity) };
		if(velocity == 0) { held.removeAt(note) }
	}

	hit { |n, velocity|
		var h, rate = this.rateAt(n);
		if(rate.notNil) {
			if(velocity > 0) { repeat.press(rate) } { repeat.release(rate) };
			if(this.drumView) { (4..6).do { |c| this.drawColumn(c) } };
			^this
		};
		if(velocity > 0) {
			this.drumNote(n) !? { |note| hits[n] = [track, note]; if(track < 8) { this.throw(track, n % 8, n div: 8) } }
		};
		h = hits[n];
		h !? { notes.value(h[0] - 1, h[1], velocity) };
		if(h.notNil and: { velocity > 0 }) { repeat.add(n, h[0], h[1], velocity) };
		if(velocity == 0) {
			hits.removeAt(n); repeat.remove(n);
			h !? {
				// Another held pad goes on repeating: back to its effect.
				if(h[0] < 8 and: { repeat.rate.notNil }) { repeat.newest(h[0]) !? { |k| this.throw(h[0], k % 8, k div: 8) } };
				this.endThrow(h[0])
			}
		}
	}

	// The APC64 is gone, so nobody can release its pads.
	letGo { rowHeld.collect(_[\column]).do { |c| this.rowRelease(c) }; hits.keys.asArray.do { |n| this.hit(n, 0) }; repeat.clear }

	// The SEQTRAK has these settings once per track, so they change just before the hit. throws keeps the normal
	// value and the one sent.
	throw { |t, column, row|
		thrown[t] = Main.elapsedTime;
		this.padParams(t).do { |p, i|
			var normal = if(throws[p].notNil) { throws[p][0] } { seqtrak.get(p) };
			var amount = if(i == column) { padColumns[i][1][row] } { 0 };
			if(normal.notNil and: { amount != 0 or: { throws[p].notNil } }) {
				var end = if(amount > 0) { p.value.max } { p.value.min };
				throws[p] = [normal, (normal + ((end - normal) * amount.abs)).round.asInteger];
				seqtrak.setNow(p, throws[p][1], this)
			}
		}
	}

	// Back to normal when the last pad is released, but not before a short tap could be heard in the effect.
	endThrow { |t|
		var time = thrown[t];
		if(time.isNil or: { hits.any { |h| h[0] == t } }) { ^this };
		SystemClock.sched((time + shortest - Main.elapsedTime).max(0), {
			if(thrown[t] == time and: { hits.any { |h| h[0] == t }.not }) {
				thrown.removeAt(t);
				this.padParams(t).do { |p| throws.removeAt(p) !? { |v| seqtrak.setNow(p, v[0], this) } }
			};
			nil
		})
	}

	update { |object, what, a, b, c|
		if(what != \value) { ^this };
		if(object === seqtrak) {
			// Changed elsewhere during a throw: that is the new normal value. But not if it's only our own coming back.
			if(c !== this and: { throws[a].notNil } and: { b != throws[a][1] }) { throws[a][0] = b };
			this.valueChanged(a)
		} { this.input(a.asString.split($/), b[0], b) }
	}

	valueChanged { |p|
		var t;
		if(shownSet.includes(p).not) { ^this };
		if(this.isExtra(p)) { ^this.rebuild };
		if(p.path.asString.beginsWith("/seqtrak/live")) { ^this.drawTransport };
		if(p === this.solo or: { p.path.asString.endsWith("/mute") }) { ^this.drawRow };
		if(p.path.asString.endsWith("/pattern_select")) {
			t = p.path.asString.split($/)[3].asInteger;
			this.columnOf(t) !? { |column| this.drawColumn(column) };
			^this
		};
		shown.do { |s, i| if(s.notNil and: { s[1] === p }) { this.drawStrip(i) } }
	}

	input { |path, value, values|
		var n = (path[1] ? "0").asInteger - 1, t;
		if(#["light", "show"].any { |x| x == path.last }) { ^this };
		if(path[0] == "strip") { if(path.size == 3) { this.touch(n, value > 0) } { this.slide(n, value) }; ^this };
		if(path == ["connected"] and: { value == 0 }) { ^this.letGo };
		if(path == ["notes"]) { ^this.playNote(values[0], values[1]) };
		if(path == ["button", "tempo"]) { ^this.tempoButton(value > 0) };
		if(path[0] == "track_control") { if(value > 0) { this.rowPress(n) } { this.rowRelease(n) }; ^this };
		if(path == ["encoder"]) { ^this.turn(value) };
		if(path == ["view"]) { 8.do { |column| this.drawColumn(column) }; this.rest; ^this };
		if(path[0] == "pad" and: { value == 0 or: { this.drumView } }) { ^this.hit(n, value) };
		if(value.isNumber.not or: { value <= 0 }) { ^this };
		switch(path[0].asSymbol,
			\pad, {
				t = this.trackAt(n % 8);
				if(t.notNil and: { n >= 16 }) { seqtrak.set(this.param(t, "pattern_select"), 7 - (n div: 8), this) }
			},
			\track, { this.selectTrack(this.trackAt(n)) },
			\button, {
				var b = path[1].asSymbol;
				case
				{ b == \play } { this.play(true) }
				{ b == \stop } { this.play(false) }
				{ b == \rec } { this.record }
				{ #[mute, solo].includes(b) } { row = b; this.drawRow }
				{ b == \left } { this.selectPage(0) }
				{ b == \right } { this.selectPage(1) }
				{ #[volume, pan, sends, channel, device].includes(b) } { this.selectMode(b) }
				{ b == \strips_off } { this.selectMode(\off) }
			}
		)
	}
}
