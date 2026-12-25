// The APC64 in DAW mode: what its controls report and what its lights and display show.
// It gives nothing a meaning. A pressed pad only lights up if someone sets its light.
//
// Everything has a path and a list of values: "pad/5" [127], "pad/5/light" [21, \full].
// Dependants get: update(apc, \value, path, values, source). source is whatever was given to set, or \device.
APC64 {
	classvar <colors, <behaviours, <views, <styles;
	var <>send, <state, <notes, controls, <missed = 0;

	*initClass {
		colors = (off: 0, dimwhite: 1, grey: 2, white: 3, red: 5, orange: 9, yellow: 13, lime: 17, green: 21,
			mint: 29, teal: 33, cyan: 37, blue: 45, purple: 49, magenta: 53, pink: 57);
		behaviours = #[dim10, dim25, dim50, dim60, dim75, dim90, full, pulse16, pulse8, pulse4, pulse2,
			blink24, blink16, blink8, blink4, blink2];
		views = IdentityDictionary[0 -> \session, 1 -> \overview, 2 -> \note, 3 -> \chord, 5 -> \drum, 6 -> \step,
			8 -> \project, 9 -> \custom];
		styles = #[off, bar, redbar, bipolar, redbipolar];
	}

	// send: a function that sends an Int8Array to the APC64's DAW port
	*new { |send| ^super.new.init(send) }

	init { |argSend|
		var add = { |note, path| notes[note] = path.asSymbol; controls[path.asSymbol] = note };
		send = argSend; state = IdentityDictionary.new; notes = IdentityDictionary.new; controls = IdentityDictionary.new;
		64.do { |i| add.(i, "pad/" ++ (i + 1)) };
		8.do { |i|
			add.(64 + i, "track_control/" ++ (i + 1));
			add.(100 + i, "track/" ++ (i + 1));
			add.(112 + i, "scene/" ++ (i + 1));
			add.(82 + i, "strip/" ++ (i + 1) ++ "/touch");
		};
		[[72, #[tempo, clear, duplicate, quantize, fixed, undo]], [91, #[play, rec, stop]], [94, #[down, up, left, right]],
			[108, #[rec_arm, mute, solo, clip_stop]], [120, #[shift, device, volume, pan, sends, channel, strips_off]]]
		.do { |group| group[1].do { |name, i| add.(group[0] + i, "button/" ++ name) } };
		add.(90, "encoder/press");
		state['connected'] = [0]; state['drums'] = [0]; state['display/show'] = [1];
	}

	get { |path| ^state[path.asSymbol] }
	connected { ^state['connected'][0] == 1 }

	// Sets a light, the display or the view, or acts as if a control was touched. Returns false if that isn't possible.
	set { |path, values, source|
		var parts = path.asString.split($/), last = parts.last, first = parts[0], n;
		path = path.asSymbol; values = values.asArray;
		if(values.isEmpty or: { values.any { |v| v.isNumber and: { v.isNaN } } }) { ^false };
		if(controls[path].notNil) {
			if(values[0].isNumber.not) { ^false };
			^this.store(path, [values[0].clip(0, 127).round.asInteger], source)
		};
		if(parts.size == 3 and: { last == "light" } and: { first != "strip" }) {
			if(controls[(first ++ "/" ++ parts[1]).asSymbol].isNil) { ^false };
			^this.setLight(path, values, behaviours, \full, source)
		};
		if(path == 'encoder/press/light') { ^this.setLight(path, values, behaviours, \full, source) };
		if(first == "strip" and: { parts.size > 1 }) {
			n = parts[1].asInteger;
			if(n.inclusivelyBetween(1, 8).not or: { parts[1] != n.asString }) { ^false };
			if(parts.size == 3 and: { last == "light" }) { ^this.setLight(path, values, styles, \bar, source) };
			if(values[0].isNumber.not) { ^false };
			if(parts.size == 2 or: { parts.size == 3 and: { last == "show" } }) {
				^this.store(path, [values[0].clip(0.0, 1.0).asFloat], source)
			};
			^false
		};
		switch(path,
			'encoder', { if(values[0].isNumber) { ^this.event(path, [values[0].clip(-63, 63).asInteger], source) } },
			'view', {
				var view = values[0].asSymbol;
				// Only these have been seen to work when asked for.
				if(#[session, note, chord, step, custom].includes(view)) {
					this.store(path, [view], source);
					if(view == \session) { this.redrawLater };
					^true
				}
			},
			// Whether the Note button shows drum pads or keys.
			'drums', { if(values[0].isNumber) { ^this.store(path, [(values[0] > 0).binaryValue], source) } },
			'display/1', { ^this.store(path, [this.line(values[0])], source) },
			'display/2', { ^this.store(path, [this.line(values[0])], source) },
			// 0 gives the display to the APC64, for its own menus. The text is kept until it is shown again.
			'display/show', { if(values[0].isNumber) { ^this.store(path, [(values[0] > 0).binaryValue], source) } },
			'display/light', { var c = this.color(values[0]); if(c.notNil) { ^this.store(path, [c], source) } }
		);
		^false
	}

	line { |text| ^text.asString.select { |c| c.ascii.inclusivelyBetween(32, 126) }.keep(14) }

	color { |c| ^if(c.isNumber) { c.clip(0, 127).round.asInteger } { colors[c.asSymbol] } }

	setLight { |path, values, names, normal, source|
		var c = this.color(values[0]), how = values[1] ? normal;
		if(how.isNumber) { how = names[how.asInteger] } { how = how.asSymbol };
		if(c.isNil or: { how.isNil } or: { names.includes(how).not }) { ^false };
		^this.store(path, [c, how], source)
	}

	store { |path, values, source|
		if(state[path] != values) {
			state[path] = values;
			if(this.connected) { this.draw(path) };
			this.changed(\value, path, values, source)
		};
		^true
	}

	// Views in which the APC64 has menus of its own on the display. In the drum view it still leaves the pads to us.
	ownView { ^#[session, overview].includes(state['view'] !? { |v| v[0] } ? \session).not }

	// Something that happens, without a lasting value.
	event { |path, values, source| this.changed(\value, path, values, source); ^true }

	// --- to the device ---

	sysex { |bytes| send.value(Int8Array.newFrom([16rF0] ++ bytes ++ [16rF7])) }
	midi { |bytes| send.value(Int8Array.newFrom(bytes)) }

	draw { |path|
		var values = state[path], parts = path.asString.split($/), n, note;
		if(path == 'view') { ^this.sysex([16r47, 0, 16r53, 16r19, 0, 1, views.findKeyForValue(values[0])]) };
		if(path == 'drums') { ^this.sysex([16r47, 0, 16r53, 16r1B, 0, 1, values[0]]) };
		if(path == 'display/show') {
			this.dawMode(values[0] == 1);
			if(values[0] == 1) { #['display/1', 'display/2'].do { |p| if(state[p].notNil) { this.draw(p) } } };
			^this
		};
		if(parts[0] == "display") {
			if(parts[1] != "light" and: { state['display/show'] == [0] }) { ^this };
			if(parts[1] == "light") { ^this.midi([16rB0, 16r59, values[0]]) };
			// At least 3 characters, as the display is known to accept those.
			n = values[0].padRight(3).ascii;
			^this.sysex([16r47, 0, 16r53, 16r10, 0, n.size + 2, parts[1].asInteger - 1] ++ n ++ [0])
		};
		if(parts[0] == "strip" and: { parts.size == 3 }) {
			n = parts[1].asInteger - 1;
			if(parts[2] == "show") {
				var v = (values[0] * 16383).round.asInteger;
				^this.midi([16rE0 + n, v & 127, v >> 7])
			};
			if(parts[2] == "light") {
				if(values[0] > 0) { this.midi([16rB0, 16r70 + n, values[0]]) };
				this.midi([16rB0, 16r68 + n, if(values[0] == 0) { 0 } { styles.indexOf(values[1]) }]);
				if(values[0] > 0 and: { state[(parts[0] ++ "/" ++ parts[1] ++ "/show").asSymbol].notNil }) {
					this.draw((parts[0] ++ "/" ++ parts[1] ++ "/show").asSymbol)
				};
				^this
			}
		};
		if(parts.last == "light") {
			note = controls[path.asString.drop(-6).asSymbol];
			if(values[0] == 0) { ^this.midi([16r90, note, 0]) };
			// The pads and both track rows have colours, the other buttons are only on or off.
			this.midi([16r90 + behaviours.indexOf(values[1]), note,
				if(note < 72 or: { note.inclusivelyBetween(100, 107) }) { values[0] } { 1 }])
		}
	}

	clear {
		controls.keysValuesDo { |path, note| if(note.inclusivelyBetween(82, 89).not) { this.midi([16r90, note, 0]) } };
		8.do { |i| this.midi([16rB0, 16r68 + i, 0]) }
	}

	redraw { state.keys.do { |path| if(#[view, drums, 'display/show'].includes(path).not) { this.draw(path) } } }
	// The APC64 clears its pads when it changes the view.
	redrawLater { [0.02, 0.15].do { |t| SystemClock.sched(t, { if(this.connected) { this.redraw }; nil }) } }

	// Call this regularly. It finds out whether the APC64 is there, and sets it up when it appears.
	check {
		missed = missed + 1;
		if(missed > 3 and: { this.connected }) { this.store('connected', [0], \device) };
		this.sysex([16r7E, 16r7F, 6, 1])
	}

	// Also decides who writes to the display.
	dawMode { |on| this.sysex([16r47, 0, 16r53, 16r1C, 0, 1, on.binaryValue]) }

	// Give the APC64 back: dark, and outside DAW mode.
	release {
		this.clear;
		2.do { |i| this.sysex([16r47, 0, 16r53, 16r10, 0, 5, i, 32, 32, 32, 0]) };
		this.dawMode(false);
		this.store('connected', [0], \device)
	}

	// --- from the DAW port ---

	noteOn { |channel, note, velocity|
		var path = notes[note];
		if(path.notNil and: { channel == if(note < 64) { 6 } { 0 } }) { this.store(path, [velocity], \device) }
	}
	noteOff { |channel, note| this.noteOn(channel, note, 0) }
	bend { |channel, value| if(channel < 8) { this.store(("strip/" ++ (channel + 1)).asSymbol, [value / 16383], \device) } }
	control { |channel, number, value|
		if(number == 90 and: { value % 64 > 0 }) { this.event('encoder', [if(value > 64) { value - 128 } { value }], \device) }
	}

	sysexIn { |bytes|
		var view;
		bytes = Array.newFrom(bytes).collect { |b| b & 255 };
		if(bytes.size > 12 and: { bytes.copyRange(1, 6) == [16r7E, 0, 6, 2, 16r47, 16r53] }) {
			missed = 0;
			if(this.connected.not) {
				this.draw('drums');
				this.dawMode(true);
				state['connected'] = [1]; state['display/show'] = [1];
				state['view'] = [\session]; this.draw('view');
				this.clear;    // an earlier program may have left lights on
				this.redrawLater;
				this.changed(\value, 'connected', [1], \device);
				this.changed(\value, 'view', [\session], \device)
			};
			^this
		};
		if(bytes.size == 9 and: { bytes.copyRange(1, 6) == [16r47, 0, 16r53, 16r19, 0, 1] }) {
			view = views[bytes[7]];
			if(view.notNil) {
				state['view'] = [view];
				this.changed(\value, 'view', [view], \device);
				if(#[session, overview, drum].includes(view)) { this.redrawLater }    // the host's pads
			}
		}
	}

	// --- from the Notes and Custom ports: playing in the APC64's own views ---

	playedNote { |port, channel, note, velocity| this.event(port, [note, velocity, channel + 1], \device) }
	playedPressure { |port, channel, note, value| this.event((port ++ "/pressure").asSymbol, [note, value, channel + 1], \device) }
	playedControl { |port, channel, number, value| this.event((port ++ "/control").asSymbol, [number, value, channel + 1], \device) }
}
