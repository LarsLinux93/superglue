// The state of a project's sound, saved by hand: mixer, patterns, mutes, sounds, effects, tempo and the movements that play.
// Not the notes, and not which sounds are loaded. The last two of each project are kept until superglue ends.
States {
	classvar <>portion = 48;    // questions at a time, so that playing isn't disturbed
	var <seqtrak, <mover, <movements, layers, saved, <busy = false, <restoring = false, silent, names, types, rest;

	*new { |seqtrak, mover, movements| ^super.newCopyArgs(seqtrak, mover, movements).init }
	init {
		var tracks = (1..11).collect { |t| "/seqtrak/track/" ++ t ++ "/" };
		var under = { |path| seqtrak.table.under(path) };
		var all = tracks.collect { |t| ["volume", "pan", "pattern_select", "mute"].collect { |n| seqtrak.table.at(t ++ n) } ++ under.(t ++ "sound") }.flat
			++ ["project", "reverb", "delay", "master_effect", "master_eq", "usb_in", "audio_in"].collect { |n| under.("/seqtrak/" ++ n) }.flat;
		layers = mover.layers; saved = IdentityDictionary.new; silent = IdentitySet.new;
		// A template would load other values, and drawn LFO waves are only made in the app.
		all = all.select { |p| p.writable and: { p.isText.not } and: { ["template_number", "user_wave", "pattern_master_step", "pattern_select_mode"].any { |n| p.path.asString.contains(n) }.not } };
		all = all.add(seqtrak.table.at("/seqtrak/dx/pitch_bend_sensitivity"));
		names = tracks.collect { |t| seqtrak.table.at(t ++ "sound/name") };
		types = all.select(_.isEffectType);
		rest = all.reject(_.isEffectType)
	}

	project { ^seqtrak.get("/seqtrak/live/project") }
	saves { ^saved[this.project ? -1] ? [] }

	// What can be set now: a setting of an effect only if the effect has it.
	settings { ^rest.select { |p| p.effectNumber == 0 or: { seqtrak.valueOf(p).notNil } } }
	normal { |p| ^mover.target(p) ? layers.normal(p) }

	// Some sounds don't have all settings, so not every question is answered. Those are remembered.
	ask { |list|
		list = list.reject { |p| silent.includes(p) };
		while { list.notEmpty } {
			var part = list.keep(portion);
			list = list.drop(portion);
			seqtrak.read(part);
			this.pause;
			silent.addAll(part.select { |p| seqtrak.get(p).isNil })
		}
	}
	pause { var end = Main.elapsedTime + 5; 0.01.wait; while { seqtrak.pending > 0 and: { Main.elapsedTime < end } } { 0.01.wait } }

	// done is called with the number of settings, or \wait \unread
	save { |done|
		if(busy) { ^done.value(\wait) };
		this.work(done) {
			var project = this.project, unknown = { |list| list.select { |p| seqtrak.get(p).isNil } }, state;
			silent.clear;
			this.ask(unknown.(types ++ names));
			this.ask(unknown.(this.settings));
			state = (values: IdentityDictionary.new, types: IdentityDictionary.new, names: names.collect { |p| seqtrak.get(p) }, moves: movements.copyAll);
			types.do { |p| state[\types][p] = this.normal(p) };
			this.settings.do { |p| this.normal(p) !? { |raw| state[\values][p] = raw } };
			if(project.isNil or: { project != this.project } or: { state[\types].size < types.size } or: { state[\values].size < 300 }) { \unread } {
				saved[project] = ([state] ++ this.saves).keep(2);
				state[\values].size + types.size
			}
		}
	}

	// The last one. When nothing has changed since, the one before. First what is known to differ, then the SEQTRAK is
	// asked for everything else. A track with another sound than before keeps its sound settings.
	// done is called with the number of settings that were put back, or \wait \nothing \unread
	restore { |done|
		var state = this.saves[0];
		if(busy) { ^done.value(\wait) };
		if(state.isNil) { ^done.value(\nothing) };
		if(this.saves.size > 1 and: { this.changes(state, []).isEmpty }) { state = this.saves[1] };
		restoring = true;
		this.work(done) {
			var project = this.project, others, wrong, count = 0, tries = 3, put = { |list|
				list.do { |c| mover.cancel(c[0]); if(layers.isHeld(c[0])) { layers.set(c[0], c[1]) } { seqtrak.set(c[0], c[1], layers); seqtrak.expect(c[0]) } };
				count = count + list.size
			};
			movements.replace(state[\moves]);
			this.ask(names.select { |p| seqtrak.get(p).isNil });
			others = names.collect { |p, i| if(seqtrak.get(p) != state[\names][i]) { "/seqtrak/track/" ++ (i + 1) ++ "/sound/" } }.reject(_.isNil);
			// Another effect loads its own values, so the types come first. Reading them back takes a moment.
			wrong = this.changes(state, others, true);
			if(wrong.notEmpty) { put.(wrong); 0.5.wait; this.pause };
			put.(this.changes(state, others));
			0.5.wait; this.pause;
			while {
				if(project == this.project) { this.readAgain(state) };
				wrong = if(project == this.project) { this.changes(state, others, true) ++ this.changes(state, others) } { [] };
				tries = tries - 1;
				wrong.notEmpty and: { tries > 0 }
			} { put.(wrong); 0.5.wait; this.pause };
			if(wrong.isEmpty and: { project == this.project }) { count } { \unread }
		}
	}

	// The settings that differ from a state, with the values they had. Unknown ones count as different.
	changes { |state, others, ofTypes = false|
		var list = List.new;
		state[if(ofTypes) { \types } { \values }].keysValuesDo { |p, raw|
			if(this.normal(p) != raw and: { others.any { |path| p.path.asString.beginsWith(path) }.not }) { list.add([p, raw]) }
		};
		// The mixer first
		^list.asArray.sort { |a, b| a[0].path.asString.size < b[0].path.asString.size }
	}
	readAgain { |state| var held = { |p| layers.isHeld(p) }; silent.clear; this.ask(state[\types].keys.asArray.reject(held)); this.ask(state[\values].keys.asArray.reject(held)) }

	work { |done, f|
		busy = true;
		{
			var result;
			try { result = f.value } { |e| e.reportError; result = \unread };
			busy = false; restoring = false;
			done.value(result)
		}.fork(SystemClock)
	}
}
