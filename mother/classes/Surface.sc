// What the APC64's controls mean: patterns on the pads, track buttons, and strips with several pages.
// The lights show what the SEQTRAK says, not what was pressed.
Surface {
	classvar <tracks, <strips, <effectB = "insertion_b/parameter/1", <>shortest = 0.3, <>padColumns;
	var <seqtrak, <apc, <>notes;
	var <page = 0, <track = 1, <mode = \volume, <modePage = 0;
	var <shown, shownSet, watchSet, last, swipes, touched, held, hits, labelTime = 0, silentTime = -5, watcher, turned = false, <taps, thrown, <repeat;
	var <row = \mute, rowHeld, soloBefore = 0;
	var <layers, <mover, <sections, launchHeld, launchUsed, launchEnd, fixedUsed, beats, <patterns, <movements, <master, <punches, <pagePunches, <meter, fingers, stale, <boost, <macros, <looks, <groups;
	var padsHeld, padsUsed = false, undoUsed = false, <states;    // in Overview: the moments whose pads are held, the first one first
	var <>silence;    // a function that ends all sounds at once
	var <>onPunch;    // called when a punch-in begins or ends: its number and true or false. 0 to 7 on the drum page, 8 to 15 on the other one

	*initClass {
		// Red is reserved for recording and deleting.
		tracks = [
			[\KICK, \orange], [\SNARE, \yellow], [\CLAP, \lime], [\HAT1, \green], [\HAT2, \mint], [\PERC1, \teal],
			[\PERC2, \cyan], [\SYNTH1, \blue], [\SYNTH2, \purple], [\DX, \magenta], [\SAMPLER, \pink],
			// No tracks of the SEQTRAK, but they have strips too. A sound engine will share AUX/USB, as it plays through the SEQTRAK's USB input. 13 isn't used.
			['AUX/USB', \mint], nil, [\MASTER, \white], [\VJ, \lime]
		];
		// What the 16 drum pads change, one column each, from the bottom to the top. Above 0: that part of the way from
		// the normal value to the maximum. Below 0: to the minimum.
		padColumns = [
			["aeg_decay_time", [0, -0.1, -0.2, -0.3]],
			["reverb_send", [0.15, 0.25, 0.37, 0.5]],
			["variation_send", [0.07, 0.13, 0.22, 0.35]],
			["filter_cutoff_frequency", [-0.27, -0.34, -0.41, -0.48]]
		];
		// Per page: a title, then [name, path below sound] for each strip. nil: not used.
		strips = IdentityDictionary[
			// The three main controls of the insert effect come between these, see channelPage. Strip 8 is Boost.
			\channel -> ["Channel strip", ["Filter", effectB], ["Resonance", "insertion_b/parameter/2"],
				["Reverb", "reverb_send"], ["Delay", "variation_send"]],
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

	// notes: a function that plays a note: channel from 0, note, velocity (0 = off).
	*new { |seqtrak, apc, notes| ^super.newCopyArgs(seqtrak, apc, notes).init }

	init {
		shown = nil ! 8; shownSet = IdentitySet.new; watchSet = shownSet; last = nil ! 8; swipes = nil ! 8; touched = false ! 8;
		held = IdentityDictionary.new; hits = IdentityDictionary.new; taps = List.new;
		rowHeld = List.new; padsHeld = List.new; fingers = nil ! 8;
		thrown = IdentityDictionary.new;
		repeat = NoteRepeat({ |t, note, velocity|
			if(velocity > 0 and: { thrown[t].notNil }) { thrown[t] = Main.elapsedTime };
			notes.value(t - 1, note, velocity)
		}, { seqtrak.get(this.transport[0]) == 1 });
		layers = Layers(seqtrak); mover = Mover(layers);
		movements = Movements(layers, { seqtrak.get(this.transport[0]) == 1 });
		movements.onChange = { this.drawRow; 8.do { |i| this.drawStrip(i) } };
		master = Master(seqtrak, layers); boost = Boost(seqtrak, layers);
		punches = MasterPunches(master, layers); pagePunches = PagePunches(seqtrak, layers, mover, master);
		// The master's column has no patterns, so the meter is there.
		meter = Meter.new;
		meter.onChange = { if(page == 1 and: { this.sessionView }) { this.drawColumn(this.columnOf(14)) } };
		meter.onReturn = { master.repeatVJ; looks.restore };    // restarted visuals have all pads off
		groups = Groups(seqtrak, layers, { |key, raw, f| master.spaced(key, raw, f) });
		macros = Macros(seqtrak, layers, { |key, raw, f| master.spaced(key, raw, f) });
		macros.onChange = { |t| this.newMacros(t) };
		looks = Looks(master.vj);
		looks.onSet = { |p, value| layers.set(p, value) };
		looks.onGet = { |p| seqtrak.get(p) };
		master.onBlack = { this.looksCleared };
		master.extras = { pagePunches.needs ++ boost.params };
		master.onReady = { if(track == 14) { this.rebuild } };
		sections = Sections(seqtrak, mover, { seqtrak.get(this.transport[0]) == 1 });
		patterns = Patterns(seqtrak, { seqtrak.get(this.transport[0]) == 1 });
		patterns.onChange = { this.drawEditing; this.drawPads };
		sections.movements = movements; sections.isBlocked = { patterns.busy.notNil };
		states = States(seqtrak, mover, movements);
		sections.onLand = { this.endPunches };
		sections.onChange = { |landed| this.drawLaunch; if(landed.notNil and: { this.mayCount(landed) } and: { sections.queued.isNil }) { this.showLanded(landed) } };
		seqtrak.onTick = { |count| repeat.tick(count); sections.tick(count); punches.tick(count); pagePunches.tick; mover.tick; movements.tick(count); this.countdown };
		seqtrak.onSilence = { |p| if(this.isAlwaysThere(p) and: { apc.ownView.not } and: { Main.elapsedTime - silentTime > 5 }) {
			silentTime = Main.elapsedTime; this.write("SEQTRAK", "no answer"); this.titleLater
		} };
		watcher = { |p| watchSet.includes(p) };    // one set, as this is asked for every setting of a new project
		seqtrak.watchers.add(watcher);
		seqtrak.addDependant(this); apc.addDependant(this);
		this.rebuild; this.drawAll
	}

	free { seqtrak.onTick = nil; seqtrak.onSilence = nil; master.free; meter.free; sections.free; seqtrak.watchers.remove(watcher); seqtrak.removeDependant(this); apc.removeDependant(this) }

	// Before the program ends: the SEQTRAK gets back whatever is held or on its way, as nobody would know the normal values afterwards.
	// done is called once it has everything, or doesn't answer.
	stop { |done|
		var settle = { |limit| var end = Main.elapsedTime + limit; while { seqtrak.pending > 0 and: { Main.elapsedTime < end } } { 0.02.wait } };
		this.letGo; this.free;
		{
			sections.params.do { |p| mover.home(p) !? { |raw| mover.cancel(p); layers.set(p, raw) } };
			2.do { layers.releaseAll; 0.1.wait };    // again for what a control had still planned
			settle.(1); 0.4.wait; settle.(1);    // by then all of it has been read back
			done.value
		}.fork(SystemClock)
	}

	// The track in a column from 0, or nil. Column 8 is free on both pages, for the moments.
	trackAt { |column| ^if(page == 0) { if(column < 7) { column + 1 } } { #[8, 9, 10, 11, 12, 14, 15][column] } }
	isTrack { |t| ^t.notNil and: { t < 12 } }    // the others have no patterns and notes
	// Which buttons under the pads do something: Mute and Solo also on the master, Solo also on the VJ channel, Rec Arm everywhere.
	hasRow { |t| ^this.isTrack(t) or: { t.notNil and: { this.isDown("fixed").not } and: { row == \arm or: { t == 14 or: { t == 15 and: { #[mute, solo].includes(row) } } } } } }
	columnOf { |t| ^(0..6).detect { |c| this.trackAt(c) == t } }
	transport { ^["live/playing", "live/recording", "project/tempo"].collect { |p| seqtrak.table.at("/seqtrak/" ++ p) } }
	quantizeParam { ^seqtrak.table.at("/seqtrak/system/record_quantize_value") }
	solo { ^seqtrak.table.at("/seqtrak/project/solo_track") }
	// Other settings may be missing with some sounds, so they don't always answer.
	isAlwaysThere { |p| ^p.path.asString.beginsWith("/seqtrak/live") or: { seqtrak.urgency(p) == 0 } }
	// The USB input has settings of the same names as a track's.
	param { |t, path| if(t == 12) { ^seqtrak.table.at("/seqtrak/usb_in/" ++ path.replace("sound/", "")) }; ^seqtrak.table.at("/seqtrak/track/" ++ t ++ "/" ++ path) }
	padParams { |t| ^padColumns.collect { |c| this.param(t, "sound/" ++ c[0]) } }
	name { ^tracks[track - 1][0].asString }

	// The filter that every track has on its own, for the punch-ins
	filter { |t| ^this.param(t, "sound/" ++ effectB) }
	filterType { |t| ^this.param(t, "sound/insertion_b/type") }
	groupTracks { ^if(page == 0) { (1..7) } { (8..11) } }

	kind { ^case { track < 8 } { \drum } { track < 10 } { \synth } { track == 10 } { \dx } { \sampler } }

	// --- which strip controls what ---

	// Strip 8 moves all of them together while it is touched.
	mixer { |title, path|
		^[title] ++ 7.collect { |c| this.trackAt(c) !? { |t| this.param(t, path) !? { |p| [tracks[t - 1][0] ++ " " ++ title, p] } } } ++ [[["DRUMS", "SYNTHS"][page] ++ " " ++ title, groups.at(page, path)]]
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

	// The filter, the sends and the insert effect of a track, and Boost on the drums and on our own synth sounds.
	channelPage { ^this.soundPage(\channel) ++ (1..3).collect { |n| this.insertStrip(n) } ++ [(boost.at(track) ?? { macros.boost(track) }) !? { |p| ["Boost", p] }] }

	// What one of the SEQTRAK's three sliders moves in the loaded insert effect, moved directly: so it has its real name
	// and range. Several delay times stay together. Of other settings that share a slider only the main one is used.
	insertStrip { |n|
		var all = (1..24).collect { |k| this.param(track, "sound/insertion_a/parameter/" ++ k) }
			.select { |p| p.notNil and: { seqtrak.valueOf(p) !? { |v| v.sliders.includes(n) } ? false } };
		var main = all.reject { |p| #["Attack", "Release", "Side Chain", "Dry/Wet"].any { |w| seqtrak.name(p).contains(w) } };
		if(main.isEmpty) { main = all };
		if(main.isEmpty or: { n > 1 and: { seqtrak.valueOf(main[0]).sliders.includes(n - 1) } }) { ^nil };    // no strip twice
		^[seqtrak.name(main[0])] ++ if(seqtrak.name(main[0]).beginsWith("Delay Time")) { main } { main.keep(1) }
	}

	// AUX/USB, master and VJ show the same on Channel strip and Device.
	ownPage {
		^switch(track,
			12, { ["inputs"] ++ [["USB", "usb_in"], ["AUX", "audio_in"]].collect { |s|
				[["volume", "volume"], ["pan", "pan"], ["reverb", "reverb_send"], ["delay", "variation_send"]].collect { |f|
					[s[0] ++ " " ++ f[0], seqtrak.table.at("/seqtrak/" ++ s[1] ++ "/" ++ f[1])] } }.flatten(1) },
			14, { ["while touched"] ++ master.strips },
			15, { ["visuals"] ++ master.vjStrips })
	}

	pages {
		if(track > 11 and: { #[channel, device].includes(mode) }) { ^[this.ownPage] };
		^switch(mode,
			\volume, { [this.mixer("volume", "volume")] },
			\pan, { [this.mixer("pan", "pan")] },
			\sends, { [this.mixer("reverb", "sound/reverb_send"), this.mixer("delay", "sound/variation_send")] },
			\channel, { [this.channelPage] },
			\device, { macros.page(track) !? { |p| [p] } ?? { [this.soundPage(\sound), this.soundPage(this.kind)] } },
			{ [["Strips off"] ++ (nil ! 8)] }
		)
	}

	// Another sound on a synth track: its strips can be others.
	newMacros { |t|
		if(shown.isNil) { ^this };
		if(t == track and: { #[channel, device].includes(mode) }) { swipes.fill(nil); ^this.rebuild };
		watchSet = watchSet.copy.addAll(macros.watched)
	}

	rebuild {
		var pages = this.pages, content, extra;
		modePage = modePage.clip(0, pages.size - 1);
		content = pages[modePage];
		if(content[1..].collect { |s| s !? { s[1] } } != shown.collect { |s| s !? { s[1] } }) { swipes.fill(nil) };
		shown = content[1..];
		this.drawTitle(content[0]);
		// These decide which settings there are, or what they are called.
		extra = if(track > 11) { [] } { switch(mode,
			\channel, { ["insertion_a/type", "insertion_b/type"] },
			\device, { ["lfo/tempo_sync", "lfo/box1_destination"] },
			{ [] }
		).collect { |path| this.param(track, "sound/" ++ path) } };
		if(track == 14) { extra = (1..3).collect { |n| seqtrak.table.at("/seqtrak/master_effect/" ++ n ++ "/type") } };    // for the names
		if(track < 8) { extra = extra ++ this.padParams(track) };    // the drum pads need them at once
		if(track < 8 and: { mode == \channel }) { extra = extra ++ boost.paramsOf(track) };    // and Boost these
		shownSet = IdentitySet.newFrom(
			(1..11).collect { |t| [this.param(t, "pattern_select"), this.param(t, "mute")] }.flat
			++ this.groupTracks.collect { |t| [this.filterType(t), this.filter(t)] }.flat ++ [this.solo, this.quantizeParam] ++ this.transport ++ extra ++ shown.reject(_.isNil).collect { |s| s[1..] }.flat
		);
		watchSet = shownSet.copy.addAll(boost.watched).addAll(macros.watched);
		seqtrak.read(shownSet.asArray);
		8.do { |i| this.drawStrip(i) }
	}

	isExtra { |p| ^p.isEffectType or: { p.path.asString.endsWith("tempo_sync") } or: { p.path.asString.endsWith("box1_destination") } }

	// --- lights and display ---

	drawAll {
		8.do { |c| this.drawColumn(c) };
		this.drawTracks; this.drawButtons; this.drawTransport; this.drawRow; this.drawLaunch
	}

	color { |t| ^tracks[t - 1][1] }

	drumView { ^apc.get('view') == [\drum] }
	// In the other views the APC64 lights the pads itself.
	overview { ^apc.get('view') == [\overview] }
	ourPads { ^#[session, overview, drum].includes((apc.get('view') ? [\session])[0]) }
	// In the drum view the 16 pads at the bottom left play a drum, at its original pitch (60).
	// The first one plays it as it is, for the others see padColumns.
	// On the sampler track the first seven play its seven samples, which are on the notes from 60.
	drumNote { |n|
		var i = n div: 8 * 4 + (n % 8);
		if(n >= 32 or: { n % 8 > 3 } or: { this.isTrack(track).not }) { ^nil };
		^if(track == 11) { if(i < 7) { 60 + i } } { 60 }
	}

	// The 16 pads next to them choose how fast a held drum repeats: ticks per note, or nil.
	rateAt { |n| ^if(n < 32 and: { n % 8 > 3 }) { NoteRepeat.rates[n div: 8][n % 8 - 4] } }

	// Pattern 1 is at the top. The two lowest rows show what was cleared or replaced: the newest, and the one before.
	drawColumn { |column|
		var t = this.trackAt(column), now;
		if(this.isTrack(t).not) { t = nil };
		now = t !? { seqtrak.get(this.param(t, "pattern_select")) };
		if(this.ourPads.not) { ^this };
		if(this.overview) { ^8.do { |s| this.drawMoment(s, column, 7 - s * 8 + column) } };
		// Column 8 is free on both pages. While a Launch button is held, it shows the moments of that section, the first at the top.
		if(launchHeld.notNil and: { column == 7 }) { ^8.do { |i| this.drawMoment(launchHeld, i, 7 - i * 8 + 7) } };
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
		if(this.trackAt(column) == 15) { ^8.do { |row| apc.set("pad/" ++ (7 - row * 8 + column + 1) ++ "/light", if(row > 5) { [\off] } { [this.color(15), if(row == looks.current) { \full } { \dim10 }] }) } };
		if(this.trackAt(column) == 14) { ^meter.lights.do { |light, row| apc.set("pad/" ++ (row * 8 + column + 1) ++ "/light", light) } };
		8.do { |row|
			apc.set("pad/" ++ (7 - row * 8 + column + 1) ++ "/light",
				if(t.isNil or: { row > 5 and: { patterns.lost(t)[row - 6].isNil } }) { [\off] } { [this.color(t), if(row == now or: { row > 5 and: { this.isDown("undo") } }) { \full } { \dim10 }] })
		}
	}

	// Dim = filled, bright = selected or in the section's loop, moving = plays or waits.
	drawMoment { |s, i, pad|
		apc.set("pad/" ++ (pad + 1) ++ "/light", case
			{ sections.isFilled(s, i).not } { [\off] }
			{ [sections.queued, sections.step].any { |w| w.notNil and: { w[\section] == s } and: { w[\moment] == i } } } { [\white, \blink8] }
			{ sections.current == [s, i] } { [\white, \pulse4] }
			{ [\white, if(sections.isChosen(s, i)) { \full } { \dim25 }] })
	}

	// Launch buttons: off = empty, dim = filled, half = in the sequence, bright = plays, blinking = waits for its turn.
	drawLaunch {
		var next = sections.waiting, soon = next.notNil and: { sections.remaining <= 96 };
		8.do { |s|
			apc.set("scene/" ++ (s + 1) ++ "/light", case
				{ next.notNil and: { next[\section] == s } and: { next[\step] != true or: { sections.plays(s).not } } } { [1, if(soon) { \blink8 } { \blink4 }] }
				{ sections.isEmptySection(s) } { [\off] }
				{ sections.current !? { sections.current[0] == s } ? false } { [1, \full] }
				{ [1, if(sections.inSequence(s)) { \dim50 } { \dim10 }] })
		};
		if(this.overview) { this.drawPads } { if(launchHeld.notNil) { this.drawColumn(7) } };
		#[up, down].do { |b| apc.set("button/" ++ b ++ "/light", [if(launchHeld.notNil) { 1 } { 0 }]) };
		this.drawEditing
	}

	sessionView { ^(apc.get('view') ? [\session])[0] == \session }
	// Undo is lit when there is something to bring back: a moment in Overview, a pattern in Session view.
	drawEditing {
		var undo = if(this.overview) { sections.undo.notNil } { this.sessionView and: { this.groupTracks.any { |t| patterns.lost(t).notEmpty } } };
		apc.set("button/duplicate/light", [1, \dim10]);
		apc.set("button/clear/light", [if(this.overview or: { this.sessionView }) { 1 } { 0 }, \dim10]);
		apc.set("button/undo/light", [if(undo) { 1 } { 0 }, \dim10])
	}

	// A held master punch-in, Shift and Fixed borrow the track buttons for the lengths printed on them.
	heldMaster { var h = rowHeld.reverse.detect { |h| h[\master].notNil }; ^h !? { h[\master] } }
	lengths { ^case { this.heldMaster.notNil } { \rate } { this.isDown("shift") } { \quantum } { this.isDown("fixed") } { \length } }
	isDown { |name| ^apc.get("button/" ++ name) == [127] }

	drawTracks {
		apc.set("drums", [if(track < 8 or: { track == 11 }) { 1 } { 0 }]);
		apc.set("display/light", [this.color(track)]);    // also the root notes in Note view
		8.do { |c|
			var t = this.trackAt(c), lengths = this.lengths;
			if(lengths.notNil) {
				var now = switch(lengths, \rate, { punches.rates[this.heldMaster] }, \quantum, { sections.quantum }, { sections.length });
				apc.set("track/" ++ (c + 1) ++ "/light", [\white, if(Sections.rates[c] == now) { \full } { \dim10 }])
			} { apc.set("track/" ++ (c + 1) ++ "/light", if(t.isNil) { [\off] } { [this.color(t), if(t == track) { \full } { \dim10 }] }) }
		}
	}

	drawButtons {
		#[volume, pan, sends, channel, device, off].do { |m|
			apc.set("button/" ++ if(m == \off) { "strips_off" } { m } ++ "/light", [1, if(m == mode) { \full } { \dim10 }])
		};
		apc.set("button/quantize/light", [1, if((seqtrak.get(this.quantizeParam) ? 0) > 0) { \full } { \dim10 }]);
		apc.set("button/left/light", [if(page == 1) { 1 } { 0 }]);
		apc.set("button/right/light", [if(page == 0) { 1 } { 0 }])
	}

	// The row under the pads: bright tracks can be heard (Mute), or the bright track is alone (Solo).
	drawRow {
		var solo = seqtrak.get(this.solo) ? 0, fixed = this.isDown("fixed");
		8.do { |c|
			var t = this.trackAt(c), bright;
			if(this.hasRow(t).not) { t = nil };
			// While Fixed is held: which tracks glide. Punch-ins: the buttons that have an effect.
			if(fixed) { bright = t !? { sections.excluded.includes(t).not } };
			if(row == \punch and: { fixed.not }) {
				t = if(c > 3) { 14 } { this.groupTracks[0] };
				bright = t !? { rowHeld.any { |h| h[\number] == (page * 8 + c) } }
			};
			if(row == \arm and: { fixed.not }) { bright = t !? { movements.armed.includes(t) or: { movements.isOn(t) } } };
			if(fixed.not and: { #[mute, solo].includes(row) }) { bright = t !? { if(row == \mute) { if(t > 13) { if(t == 14) { master.bypassed.not } { looks.current.notNil } } { (seqtrak.get(this.param(t, "mute")) ? 0) == 0 } } { if(t > 13) { if(t == 14) { master.alone } { looks.soloed } } { solo == t } } } };
			apc.set("track_control/" ++ (c + 1) ++ "/light", if(t.isNil) { [\off] } { if(row == \arm and: { fixed.not } and: { movements.armed.includes(t) }) { [\red, \full] } { [this.color(t), if(bright) { \full } { \dim10 }] } })
		};
		// It moves while a track is armed, so that isn't forgotten either.
		apc.set("button/rec_arm/light", [1, case { movements.armed.notEmpty } { \pulse4 } { row == \arm } { \full } { \dim10 }]);
		apc.set("button/clip_stop/light", [1, if(row == \punch) { \full } { \dim10 }]);
		apc.set("button/fixed/light", [1, if(sections.glides) { \full } { \dim10 }]);
		apc.set("button/mute/light", [1, if(row == \mute) { \full } { \dim10 }]);
		// It moves while a track is alone, so that isn't forgotten on the other page or row.
		apc.set("button/solo/light", [1, case { solo > 0 or: { master.alone } or: { looks.soloed } } { \pulse4 } { row == \solo } { \full } { \dim10 }])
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
		if(p.isOwn) { ^v.centred };
		if(p.path.asString.endsWith(effectB)) { ^true };
		^v.kind == \pan or: { v.text(v.min).beginsWith("-") and: { v.text(v.max).asFloat > 0 } }
	}

	// The place from 0 to 1 where a setting does nothing, or nil if it has no such middle.
	middle { |p|
		var v;
		if(this.isCentred(p).not) { ^nil };
		v = seqtrak.valueOf(p);
		if(p.isOwn) { ^0.5 };
		if(p.path.asString.endsWith(effectB)) { ^if(v.max > 256) { v.norm(256) } };    // the filter is open
		if(v.kind == \pan) { ^v.norm(64) };
		^if(v.kind == \number) { v.norm((v.offset.neg / v.scale).round.asInteger) }
	}

	drawStrip { |i|
		var s = shown[i], path = "strip/" ++ (i + 1), norm;
		norm = s !? { seqtrak.norm(s[1]) };
		if(norm.isNil) { apc.set(path ++ "/light", [\off]); ^this };
		apc.set(path ++ "/show", [norm]);
		apc.set(path ++ "/light", [this.color(if(#[channel, device].includes(mode)) { track } { this.trackAt(i) ? 14 }),
			if(movements.isRecording(s[1])) { if(this.isCentred(s[1])) { \redbipolar } { \redbar } } { if(this.isCentred(s[1])) { \bipolar } { \bar } }])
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
		if(this.hasRow(t).not) { t = nil };
		if(this.isDown("fixed")) {
			fixedUsed = true;
			t !? { if(sections.excluded.includes(t)) { sections.excluded.remove(t) } { sections.excluded.add(t) } };
			^this.drawRow
		};
		if(row == \punch) { ^this.punch(column) };
		if(t.isNil) { ^this };
		if(row == \arm) { ^this.armButton(t) };
		if(t == 15 and: { row == \solo }) { rowHeld.add((column: column, look: looks.soloed.not, time: Main.elapsedTime)); ^this.lookSwitch };
		if(t == 15) { looks.allOff; this.write("VJ", "all pads off"); this.titleLater; this.drawPads; ^this.drawRow };
		if(t == 14 and: { row == \mute } and: { this.isDown("shift") }) { ^this.resetMaster };
		if(t == 14) { rowHeld.add((column: column, switch: row, time: Main.elapsedTime)); ^this.masterSwitch(row) };
		if(row == \solo and: { master.alone }) { this.masterSwitch(\solo) };
		p = if(row == \mute) { this.param(t, "mute") } { this.solo };
		before = seqtrak.get(p);
		if(before.isNil) { ^this };
		if(row == \mute) {
			rowHeld.add((column: column, param: p, mute: true, time: Main.elapsedTime));
			layers.hold(p, \row, if(before == 0) { 125 } { 0 });
			^this.drawRow
		};
		if(rowHeld.any { |h| h[\param] === p }.not) { soloBefore = before };
		rowHeld.add((column: column, track: t, param: p, before: before, time: Main.elapsedTime));
		seqtrak.set(p, if(before == t) { 0 } { t }, this);
		this.drawRow
	}

	// Shift + Mute of the master. Its movements end too, or it wouldn't stay neutral. Stored moments keep theirs.
	resetMaster {
		var stay;
		movements.removeTrack(14);
		stay = master.reset;
		this.write("MASTER", case { stay.isNil } { "not ready" } { stay.isEmpty } { "FX neutral" } { "FX" ++ stay.join("+") ++ " unchanged" });
		this.titleLater
	}
	// Solo of the VJ channel: only the kick strikes in the visuals.
	lookSwitch {
		looks.solo(looks.soloed.not);
		this.write("VJ", if(looks.soloed) { "only kick" } { "all as before" }); this.titleLater;
		this.drawRow
	}
	looksCleared { looks.cleared; this.drawPads; this.drawRow }
	masterSwitch { |which|
		if(which == \mute) { master.bypass(master.bypassed.not); this.write("MASTER", if(master.bypassed) { "effects off" } { "effects on" }) } {
			if(master.alone.not) { seqtrak.set(this.solo, 0, this); soloBefore = 0 };
			master.solo(master.alone.not);
			this.write("MASTER", if(master.alone) { "kick and bass" } { "all tracks" })
		};
		this.titleLater;
		this.drawRow
	}

	rowRelease { |column|
		var h = rowHeld.detect { |h| h[\column] == column }, other;
		if(h.isNil) { ^this };
		rowHeld.remove(h);
		if(h[\punch].notNil) { this.endPunch(h); ^this.drawRow };
		if(h[\look].notNil) { if(Main.elapsedTime - h[\time] >= NoteRepeat.tap and: { h[\look] == looks.soloed }) { this.lookSwitch }; ^this };
		if(h[\switch].notNil) { if(Main.elapsedTime - h[\time] >= NoteRepeat.tap) { this.masterSwitch(h[\switch]) }; ^this };
		if(h[\mute].notNil) {
			if(Main.elapsedTime - h[\time] < NoteRepeat.tap) { layers.keep(h[\param], \row); layers.release(h[\param], \alone) } { layers.release(h[\param], \row) };
			^this.drawRow
		};
		if(Main.elapsedTime - h[\time] < NoteRepeat.tap) { soloBefore = seqtrak.get(this.solo) ? 0; ^this };
		other = rowHeld.reverse.detect { |o| o[\param] === this.solo };
		seqtrak.set(this.solo, other !? { other[\track] } ? soloBefore, this);
		this.drawRow
	}

	// Rec Arm: a tap arms a track, so that its strips are recorded while the SEQTRAK plays. With Clear: remove its movements.
	armButton { |t|
		if(this.isDown("clear")) {
			this.write(tracks[t - 1][0].asString, if(movements.removeTrack(t)) { "movement gone" } { "no movement" }); ^this.titleLater
		};
		movements.toggle(t)
	}

	// Punch-ins. The right half plays the master channel, with four different ones on each page.
	// The left half is for all tracks of the page.
	// Those that grow do so up to a waiting launch, or for one bar.
	punch { |column|
		var h, length = sections.untilNext !? { |r| (r - sections.lead).max(1) } ? 96, n;
		if(column > 3) {
			n = page * 4 + column - 4;
			h = (column: column, punch: column, master: n, number: page * 8 + column);
			rowHeld.add(h);
			punches.begin(n, length);
			onPunch.value(h[\number], true);
			this.write(MasterPunches.list[n][0], this.lengthName(punches.rates[n]));
			this.drawTracks;
			^this.drawRow
		};
		n = page * 8 + column;
		h = (column: column, punch: column, number: n, time: Main.elapsedTime);
		rowHeld.add(h);
		h[\works] = pagePunches.begin(n, this.groupTracks, length);
		this.write(PagePunches.names[n], if(h[\works]) { "" } { if(n == 3) { "no side chain" } { "no filter" } });
		if(h[\works]) { onPunch.value(n, true) };    // otherwise there is nothing to hear
		this.drawRow
	}
	endPunch { |h|
		if(h[\master].notNil) { punches.end(h[\master]); onPunch.value(h[\number], false); this.drawTracks; ^this.titleLater };
		pagePunches.end(h[\number]);
		if(h[\works]) { onPunch.value(h[\number], false) };
		this.titleLater
	}
	// A launch lands: held punch-ins end by themselves.
	endPunches {
		rowHeld.select { |h| h[\punch].notNil }.do { |h| rowHeld.remove(h); this.endPunch(h) };
		this.drawRow
	}

	// --- sections ---

	// A tap launches, so that happens when the button is released. Holding it shows and chooses the moments, and the encoder sets
	// the repeats. Another one meanwhile makes a sequence. With Fixed, a launch waits for the end of the section that plays.
	launchButton { |s, on|
		var result;
		if(on and: { s == 7 } and: { this.isDown("shift") }) { ^this.panic };
		if(on and: { s == 4 } and: { this.isDown("undo") }) { undoUsed = true; ^this.restoreState };
		if(on) {
			if(this.isDown("duplicate")) {
				result = sections.store(s);
				this.write("Section " ++ (s + 1), case { result == \full } { "full" } { result.isNil } { "not ready" } { "stored " ++ (result + 1) });
				this.titleLater;
				^this
			};
			if(this.isDown("fixed")) { fixedUsed = true };
			if(launchHeld.notNil and: { launchHeld != s }) { launchUsed = true; ^this.makeSequence(launchHeld, s) };
			this.leaveMoments;
			launchHeld = s; launchUsed = false; launchEnd = this.isDown("fixed");
			this.drawColumn(7); this.drawLaunch; this.showSelected
		} {
			if(launchHeld != s) { ^this };
			this.leaveMoments;
			if(launchUsed.not and: { patterns.busy.notNil }) { launchUsed = true; this.write("Pattern", "wait") };
			if(launchUsed.not) {
				result = sections.launch(s, launchEnd or: { this.isDown("fixed") });
				if(#[empty, cancelled].includes(result)) { this.write("Section " ++ (s + 1), result.asString) }
			};
			this.titleLater
		}
	}

	// Shift + Quantize, labelled Record. (Shift + Launch 5, labelled Save, never arrives: the APC64 saves its own project then.) Without moments, the scenes of the SEQTRAK become some, with the levels that were saved.
	saveState {
		if(states.busy or: { seqtrak.isLoading }) { ^this.write("Save", "wait") };
		this.write("Save", "reading");
		states.save { |result|
			if(result.isNumber.not) { this.write("Save", "not ready") } {
				this.write("Saved", result.asString ++ " settings");
				sections.importScenes { |n| this.write("Saved", if(n.isNil) { "without scenes" } { n.asString ++ if(n == 1) { " scene" } { " scenes" } }); this.titleLater }
			};
			this.titleLater
		}
	}
	// Undo + Launch 5. Everything that was put on top of the sound ends too.
	restoreState {
		if(states.saves.isEmpty) { this.write("Restore", "nothing saved"); ^this.titleLater };
		if(states.busy or: { seqtrak.isLoading }) { ^this.write("Restore", "wait") };
		if(patterns.busy.notNil) { ^this.write("Pattern", "wait") };
		this.endPunches; sections.leave;
		if(master.bypassed) { master.bypass(false) }; if(master.alone) { master.solo(false) };
		this.drawRow;
		this.write("Restore", "working");
		states.restore { |result|
			this.write("Restored", if(result.isNumber) { if(result == 0) { "no changes" } { result.asString ++ " changed" } } { "not all" });
			this.titleLater
		}
	}

	// Overview: a tap chooses a moment, so that happens when the pad is released. Holding it shows its length, and the encoder
	// changes that. Another pad of the section meanwhile makes a loop. With Duplicate or Clear held, a pad stores or empties its moment.
	overviewPad { |s, i|
		var line = "Section " ++ (s + 1);
		if(launchHeld.notNil) { launchUsed = true };
		case
		{ this.isDown("duplicate") } { this.write(line, if(sections.storeAt(s, i).isNil) { "not ready" } { "stored " ++ (i + 1) }) }
		{ this.isDown("clear") } { this.write(line, if(sections.remove(s, i)) { "cleared " ++ (i + 1) } { "empty" }) }
		{
			if(padsHeld.isEmpty) { padsUsed = false; this.showLength(s, i) } { padsUsed = true; this.makeLoop(padsHeld[0], [s, i]) };
			^padsHeld.add([s, i])
		};
		this.titleLater
	}
	overviewRelease { |s, i|
		var place = padsHeld.detectIndex(_ == [s, i]);
		if(place.isNil) { ^this };
		padsHeld.removeAt(place);
		if(padsUsed.not) { this.write("Section " ++ (s + 1), if(sections.select(s, i)) { "moment " ++ (i + 1) } { "empty" }) };
		this.titleLater
	}

	makeLoop { |a, b|
		var n;
		if(a[0] != b[0]) { ^this.write("Loop", "one section") };
		if(patterns.busy.notNil) { ^this.write("Pattern", "wait") };
		n = sections.setLoop(a[0], a[1], b[1]);
		this.write("Section " ++ (a[0] + 1), if(n > 1) { this.loopText(a[0]) } { "nothing to do" })
	}
	loopText { |s| var l = sections.loops[s]; ^"loop " ++ (l[0] + 1) ++ "-" ++ (l[1] + 1) }

	makeSequence { |a, b|
		var n, ends = [a, b].sort + 1;
		if(patterns.busy.notNil) { ^this.write("Pattern", "wait") };
		n = sections.playBetween(a, b, launchEnd or: { this.isDown("fixed") });
		this.write("Sections " ++ ends[0] ++ "-" ++ ends[1], if(n > 1) { n.asString ++ " in sequence" } { "nothing to do" })
	}

	// How often a section plays in a sequence
	turnRepeats { |by|
		if(sections.isEmptySection(launchHeld)) { ^this };
		launchUsed = true;
		sections.setRepeats(launchHeld, sections.repeats[launchHeld] + by);
		this.write("Section " ++ (launchHeld + 1), sections.repeats[launchHeld].asString ++ "x = " ++ this.barsText(sections.stepsOfSection(launchHeld) * sections.repeats[launchHeld]))
	}
	barsText { |steps| ^if(steps % 16 > 0) { steps.asString ++ " steps" } { (steps div: 16).asString ++ if(steps == 16) { " bar" } { " bars" } } }

	// 0 to 128 bars, 0 is automatic. Shift changes it by single bars, also from the automatic length.
	turnLength { |by|
		var m = padsHeld.last, bars, sizes = [1, 2, 4, 8, 16, 32, 64, 128], next;
		if(sections.isFilled(*m).not) { ^this };
		padsUsed = true;
		bars = sections.lengths[m[0]][m[1]] !? { |steps| steps / 16 } ? 0;
		if(this.isDown("shift")) {
			if(bars == 0) { bars = sections.stepsOf(*m) / 16 };
			next = (if(by > 0) { bars.floor } { bars.ceil } + by).clip(1, 128)
		} {
			next = if(by > 0) { sizes.detect(_ > bars) ? 128 } { sizes.reverse.detect(_ < bars) ? 0 }
		};
		sections.setLength(m[0], m[1], if(next > 0) { (next * 16).asInteger });
		this.showLength(*m)
	}
	showLength { |s, i|
		var text;
		if(sections.isFilled(s, i).not) { ^this.write("Section " ++ (s + 1), "empty") };
		text = this.barsText(sections.stepsOf(s, i));
		if(sections.lengths[s][i].isNil) { text = "auto " ++ text };
		this.write("Moment " ++ (s + 1) ++ "." ++ (i + 1), text)
	}
	undo {
		sections.undoLast !? { |u| this.write("Section " ++ (u[0] + 1), "undone " ++ (u[1] + 1)); this.titleLater }
	}
	leaveMoments { if(launchHeld.notNil) { launchHeld = nil; this.drawColumn(7); this.drawLaunch } }
	// Up and down choose the one before or after, also in views without room for the column.
	stepMoment { |by|
		if(launchHeld.notNil) {
			launchUsed = true;
			if(sections.stepBy(launchHeld, by)) { this.showSelected }
		}
	}
	drawPads { 8.do { |c| this.drawColumn(c) } }

	showSelected {
		this.write("Section " ++ (launchHeld + 1),
			case { sections.isEmptySection(launchHeld) } { "empty" } { sections.hasLoop(launchHeld) } { this.loopText(launchHeld) } { "moment " ++ (sections.selected[launchHeld] + 1) })
	}
	showLanded { |w| this.write("Section " ++ (w[\section] + 1), "moment " ++ (w[\moment] + 1)); this.titleLater }

	// A loop goes on by itself, so it only uses the display while nothing else does.
	mayCount { |w| ^padsHeld.isEmpty and: { w[\step] != true or: { apc.ownView.not and: { touched.includes(true).not } } } }

	// Bars, then the beats of the last bar
	countdown {
		var left = sections.remaining, text;
		if(left.isNil) { beats = nil; ^this };
		text = (left / 24).roundUp.asInteger;
		if(text != beats) {
			beats = text;
			this.drawLaunch;
			if(touched.includes(true).not and: { launchHeld.isNil } and: { this.mayCount(sections.waiting) }) {
				this.write("Section " ++ (sections.waiting[\section] + 1), if(text > 4) { "in " ++ (text / 4).roundUp.asInteger ++ " bars" } { "in " ++ text })
			}
		}
	}

	// A tap switches glides on or off, unless it was held for something else.
	fixedButton { |on|
		if(on) { fixedUsed = false; this.write("Glide", this.lengthName(sections.length)) } {
			if(fixedUsed.not) {
				sections.glides = sections.glides.not;
				this.write("Glide", if(sections.glides) { this.lengthName(sections.length) } { "off" })
			};
			this.titleLater
		};
		this.drawTracks; this.drawRow
	}
	lengthName { |ticks| ^Sections.rateNames[Sections.rates.indexOf(ticks)] }

	chooseLength { |i|
		var n = this.heldMaster;
		if(n.notNil) { punches.setRate(n, Sections.rates[i]); this.write(MasterPunches.list[n][0], Sections.rateNames[i]); ^this.drawTracks };
		if(this.lengths == \quantum) { sections.quantum = Sections.rates[i]; this.write("Launch", Sections.rateNames[i]) } {
			fixedUsed = true; sections.length = Sections.rates[i]; this.write("Glide", Sections.rateNames[i])
		};
		this.titleLater; this.drawTracks
	}

	// --- patterns ---

	// The pads of the VJ column: a look for the visuals, with new values at every press.
	lookPad { |slot|
		if(slot > 5) { ^this };
		looks.choose(slot);
		this.write("VJ", looks.name); this.titleLater;
		this.drawPads; this.drawRow
	}

	// A pad in Session view. Clear, Undo and Duplicate change what it does, and the two lowest rows only answer to Undo.
	patternPad { |t, slot|
		var shift = this.isDown("shift"), place = { |i| "P" ++ (i + 1) }, title = tracks[t - 1][0].asString, item;
		var done = { |text| { |result| this.write(title, this.resultText(result, text)); this.titleLater; this.drawPads } };
		var edit = this.isDown("undo") or: { slot < 6 and: { this.isDown("clear") or: { shift and: { this.isDown("duplicate") } } } };
		if(edit.not) {
			if(slot < 6 and: { patterns.busy != t }) { seqtrak.set(this.param(t, "pattern_select"), slot, this) };
			^this
		};
		if(states.restoring) { ^done.("").value(\busy) };
		if(sections.isNear) { ^done.("").value(\waiting) };    // it could change the pattern in the middle
		case
		{ this.isDown("undo") and: { shift } } {
			if(slot > 5) { ^this };
			if(patterns.lost(t)[1].notNil) { patterns.restore(t, 1, slot, done.(place.(slot) ++ " redone")) } { patterns.copy(t, slot, done.("copy in " ++ place.(slot))) }
		}
		{ this.isDown("undo") } {
			var level = if(slot == 7) { 1 } { 0 };
			item = patterns.lost(t)[level];
			patterns.restore(t, level, nil, done.(item !? { place.(item[\slot]) ++ " is back" } ? ""))
		}
		{ this.isDown("clear") } { patterns.clear(t, slot, done.(place.(slot) ++ " cleared")) }
		{ patterns.double(t, slot, done.(place.(slot) ++ " doubled")) }
	}
	resultText { |result, text|
		^(empty: "empty", nothing: "nothing there", longest: "is 8 bars", same: "same pattern", busy: "wait", waiting: "launch waits",
			playing: "stop or mute", unread: "not changed", locks: "has locks", unequal: "check pattern")[result] ? text
	}

	// Stops playback and everything that still sounds.
	panic {
		sections.cancel; repeat.clear;
		this.play(false);
		silence.value;
		this.write("Panic", "all stopped"); this.titleLater
	}

	// How the SEQTRAK quantizes recordings, in all projects
	quantizeButton { |on| if(on) { if(this.isDown("shift")) { this.saveState } { this.showQuantize } } { this.titleLater } }
	showQuantize {
		this.write("Rec quantize", ["off", "1/32", "1/16 triplet", "1/16", "1/8 triplet", "1/8"][seqtrak.get(this.quantizeParam) ? -1] ? "not ready")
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
		if(this.isDown("quantize")) {
			seqtrak.get(this.quantizeParam) !? { |now| seqtrak.set(this.quantizeParam, now + steps.sign, this) };
			^this.showQuantize
		};
		if(padsHeld.notEmpty) { ^this.turnLength(steps) };
		if(launchHeld.notNil) { ^this.turnRepeats(steps) };
		if(apc.get('button/tempo') == [127]) { if(tempo.notNil) { turned = true; this.setTempo(tempo + steps) }; ^this };
		// On its own it sets how the strips respond. In its own views the APC64 needs the encoder for its menus.
		if(apc.ownView.not) { Swipe.turn(steps); this.write("Strip curve", "fine " ++ (Swipe.fine * 100).round.asInteger ++ "%"); this.titleLater }
	}

	setTempo { |bpm| seqtrak.set(this.transport[2], bpm, this); this.showTempo }
	showTempo { this.write("Tempo", seqtrak.text(this.transport[2]) ? "") }

	// Moves the value from where it is, see Swipe. Shift makes it finer.
	slide { |i, finger|
		var s = shown[i], before = last[i];
		last[i] = finger;
		if(s.isNil or: { touched[i].not }) { ^this };
		if(swipes[i].isNil) { ^this.beginSwipe(i) };
		if(before.isNil) { ^this };
		swipes[i].do { |w|
			w[1].move(before, finger, if(apc.get('button/shift') == [127]) { 0.2 } { 1 }, movements.wants(w[0]));
			this.move(i, w[0], w[1].place)
		};
		this.showValue(i)
	}
	beginSwipe { |i|
		var list = shown[i] !? { |s| s[1..] } ? [];
		// Several settings on one strip move by the same distance, each from where it is.
		swipes[i] = if(list.notEmpty and: { list.every { |p| seqtrak.norm(p).notNil } }) {
			list.collect { |p| [p, Swipe(seqtrak.norm(p), this.middle(p))] }
		}
	}

	// The normal value, unless the setting is being recorded or already has a movement: then the finger only holds it.
	move { |i, p, norm|
		var v = seqtrak.valueOf(p);
		if(fingers[i].notNil and: { (shown[i] ? []).includes(fingers[i][0]).not }) { this.letFinger(i) };
		if(v.notNil and: { p.isEffectType.not } and: { p.momentary or: { movements.wants(p) } or: { movements.has(p) } or: { (fingers[i] ? []).includes(p) } }) {
			var raw = v.unnorm(norm);
			fingers[i] = (fingers[i] ? []).asSet.add(p).asArray;
			layers.hold(p, \finger, raw);
			^movements.record(p, raw)
		};
		sections.grab(p);
		seqtrak.setNorm(p, norm, this);
		layers.drop(p)
	}
	letFinger { |i|
		var list = fingers[i] ? [];
		fingers[i] = nil;
		list.do { |p| movements.finish(p); layers.release(p, \finger) }
	}

	touch { |i, on|
		if(on.not) { this.letFinger(i) };
		touched[i] = on; last[i] = nil; swipes[i] = nil;
		if(on) { this.beginSwipe(i); this.showValue(i) } { this.titleLater }
	}

	// A held note ends on the track where it began.
	playNote { |note, velocity|
		if(velocity > 0) { held[note] !? { |t| notes.value(t - 1, note, 0) }; held[note] = if(this.isTrack(track)) { track } };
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
	letGo { 8.do { |i| this.letFinger(i) }; launchHeld = nil; padsHeld.clear; rowHeld.collect(_[\column]).do { |c| this.rowRelease(c) }; hits.keys.asArray.do { |n| this.hit(n, 0) }; repeat.clear }

	// The SEQTRAK has these settings once per track, so they change just before the hit.
	throw { |t, column, row|
		thrown[t] = Main.elapsedTime;
		this.padParams(t).do { |p, i|
			var normal = layers.normal(p), amount = if(i == column) { padColumns[i][1][row] } { 0 };
			if(amount == 0) { layers.release(p, \pad) } {
				var end = if(amount > 0) { p.value.max } { p.value.min };
				normal !? { layers.hold(p, \pad, (normal + ((end - normal) * amount.abs)).round.asInteger) }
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
				this.padParams(t).do { |p| layers.release(p, \pad) }
			};
			nil
		})
	}

	update { |object, what, a, b, c|
		if(what == \loading) { if(a) { boost.newProject; macros.newProject } { boost.loaded; macros.loaded }; ^this.showLoading(a) };
		if(what == \sound) { macros.newSound(a); ^boost.newSound(a) };
		if(what != \value) { ^this };
		if(object === seqtrak) {
			if(a.path == '/seqtrak/live/project') { layers.dropAll; fingers.fill(nil); movements.forget; master.forget; groups.forget; rowHeld.select { |h| h[\punch].notNil }.do { |h| rowHeld.remove(h); this.endPunch(h) }; rowHeld.removeAllSuchThat { |h| h[\look].isNil }; this.drawRow };    // the visuals belong to no project
			layers.changedElsewhere(a, b, c);
			if(c !== layers) { mover.cancel(a) };    // a knob or another controller takes over
			boost.arrived(a); macros.arrived(a);
			this.valueChanged(a)
		} { this.input(a.asString.split($/), b[0], b) }
	}

	// Until then the lights still show the project before.
	showLoading { |on| if(on) { this.write("Project " ++ ((seqtrak.get("/seqtrak/live/project") ? 0) + 1), "loading") } { this.titleLater } }

	valueChanged { |p|
		var t;
		if(shownSet.includes(p).not) { ^this };
		if(this.isExtra(p)) { ^this.rebuild };
		if(p.path.asString.beginsWith("/seqtrak/live")) { ^this.drawTransport };
		if(p === this.quantizeParam) { ^this.drawButtons };
		if(p === this.solo or: { p.path.asString.endsWith("/mute") }) { ^this.drawRow };
		if(p.path.asString.endsWith("/pattern_select")) {
			t = p.path.asString.split($/)[3].asInteger;
			this.columnOf(t) !? { |column| this.drawColumn(column) };
			^this
		};
		shown.do { |s, i| if(s.notNil and: { s[1] === p }) {
			if(touched[i].not and: { p.isOwn or: { #[master, group].includes(layers.top(p)) } }) { this.drawSoon(i) } { this.drawStrip(i) };
			// The strip for all of them rests where the highest one is.
			if(i < 7 and: { shown[7].notNil } and: { groups.isOne(shown[7][1]) }) { this.drawSoon(7) }
		} }
	}

	// Punch-ins and movements can change the master strips at every tick. Drawing takes longer than that is worth.
	drawSoon { |i|
		if(stale.notNil) { stale.add(i); ^this };
		stale = Set[i];
		SystemClock.sched(0.04, { var list = stale; stale = nil; list.do { |k| this.drawStrip(k) }; nil })
	}

	input { |path, value, values|
		var n = (path[1] ? "0").asInteger - 1, t;
		// Channel 15 of Custom mode goes to the visuals. Follow which of their pads are on, and the fader that clears them.
		if(path[0] == "custom") {
			if(values[2] == 15) {
				if(path.size == 1 and: { values[0].inclusivelyBetween(16, 47) } and: { values[1] > 0 }) { looks.pressed(values[0] - 16) };
				if(path[1] == "control" and: { values[0] == 27 } and: { values[1] > 125 }) { this.looksCleared }
			};
			^this
		};
		if(#["light", "show"].any { |x| x == path.last }) { ^this };
		if(path[0] == "strip") { if(path.size == 3) { this.touch(n, value > 0) } { this.slide(n, value) }; ^this };
		if(path == ["connected"] and: { value == 0 }) { ^this.letGo };
		if(path == ["notes"]) { ^this.playNote(values[0], values[1]) };
		if(path == ["button", "tempo"]) { ^this.tempoButton(value > 0) };
		if(path[0] == "track_control") { if(value > 0) { this.rowPress(n) } { this.rowRelease(n) }; ^this };
		if(path[0] == "scene") { ^this.launchButton(n, value > 0) };
		if(path == ["button", "fixed"]) { ^this.fixedButton(value > 0) };
		if(path == ["button", "quantize"]) { ^this.quantizeButton(value > 0) };
		// In Overview it acts when it is released, as it is also held for Launch 5.
		if(path == ["button", "undo"]) {
			if(value > 0) { undoUsed = false } { if(this.overview and: { undoUsed.not }) { this.undo } };
			^if(this.overview.not) { this.drawPads }
		};
		if(path == ["button", "shift"]) { ^this.drawTracks };
		if(path == ["encoder"]) { ^this.turn(value) };
		if(path == ["view"]) { launchHeld = nil; padsHeld.clear; this.drawPads; this.drawLaunch; this.rest; ^this };
		if(path[0] == "pad" and: { this.overview }) { ^if(value > 0) { this.overviewPad(7 - (n div: 8), n % 8) } { this.overviewRelease(7 - (n div: 8), n % 8) } };
		if(path[0] == "pad" and: { value > 0 } and: { launchHeld.notNil } and: { n % 8 == 7 }) {
			launchUsed = true;
			if(sections.select(launchHeld, 7 - (n div: 8))) { this.showSelected } { this.write("Moment " ++ (8 - (n div: 8)), "empty") };
			^this
		};
		if(path[0] == "pad" and: { value == 0 or: { this.drumView } }) { ^this.hit(n, value) };
		if(value.isNumber.not or: { value <= 0 }) { ^this };
		switch(path[0].asSymbol,
			\pad, {
				t = this.trackAt(n % 8);
				if(t == 15 and: { this.ourPads }) { ^this.lookPad(7 - (n div: 8)) };
				if(this.isTrack(t) and: { this.ourPads }) { this.patternPad(t, 7 - (n div: 8)) }
			},
			\track, { if(this.lengths.notNil) { ^this.chooseLength(n) }; this.selectTrack(this.trackAt(n)) },
			\button, {
				var b = path[1].asSymbol;
				case
				{ b == \play } { this.play(true) }
				{ b == \stop } { this.play(false) }
				{ b == \rec } { this.record }
				{ b == \up } { this.stepMoment(-1) }
				{ b == \down } { this.stepMoment(1) }
				{ b == \rec_arm } { row = \arm; this.drawRow }
				{ b == \clip_stop } { row = \punch; this.drawRow }
				{ #[mute, solo].includes(b) } { row = b; this.drawRow }
				{ b == \left } { this.selectPage(0) }
				{ b == \right } { this.selectPage(1) }
				{ #[volume, pan, sends, channel, device].includes(b) } { this.selectMode(b) }
				{ b == \strips_off } { this.selectMode(\off) }
			}
		)
	}
}
