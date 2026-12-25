// Punch-ins on the tracks of a page: filters, shorter sounds and pitch. And one that lets the kick pump the whole mix.
// Those that grow need length ticks for it. Everything is a held value, so letting go brings the normal one back.
PagePunches {
	classvar <names, <>highPass = 0.8, <>lowPass = 0.2, <>shortest = 12;
	var <seqtrak, <layers, <mover, <master, active, bends, now = 0;
	var <>onBend;    // sends a pitch bend to the SEQTRAK: channel from 0, value from 0 to 16383

	*initClass { names = IdentityDictionary[0 -> "High-pass", 1 -> "Short", 2 -> "Slide up", 3 -> "Pumping", 8 -> "High-pass", 9 -> "Low-pass", 10 -> "Octave up", 11 -> "Octave down"] }

	*new { |seqtrak, layers, mover, master| ^super.newCopyArgs(seqtrak, layers, mover, master).init }
	init { active = IdentityDictionary.new; bends = List.new }

	at { |path| ^seqtrak.table.at("/seqtrak/" ++ path) }
	key { |n| ^("page" ++ n).asSymbol }
	filter { |t| ^this.at("track/" ++ t ++ "/sound/insertion_b/parameter/1") }
	hasFilter { |t| ^seqtrak.text(this.at("track/" ++ t ++ "/sound/insertion_b/type")) == "LP-HP FILTER" }
	// The bend range settings of a track, with their value for an octave. DX has its own.
	ranges { |t| ^if(t == 10) { [[this.at("dx/pitch_bend_sensitivity"), 76]] } { [[this.at("track/" ++ t ++ "/sound/pitch_bend_range_upper"), 76], [this.at("track/" ++ t ++ "/sound/pitch_bend_range_lower"), 52]] } }
	compressor { ^this.at("master_effect/4/type") }

	// What has to be known before it can be changed
	needs {
		^[this.at("project/tempo"), this.compressor, this.at("master_effect/4/on_off"), this.at("master_effect/4/side_chain_part")]
			++ (1..Master.last).collect { |t| [this.at("track/" ++ t ++ "/sound/aeg_decay_time"), this.at("track/" ++ t ++ "/sound/aeg_release_time")] ++ this.ranges(t).collect(_[0]) }.flat
			++ master.settings(this.compressor)
	}

	// Returns whether there is anything to change.
	begin { |n, tracks, length|
		var list = List.new;    // setting, value, ticks
		tracks = tracks.select { |t| t <= Master.last };
		this.end(n);
		switch(names[n],
			"High-pass", { list = this.filters(tracks, highPass, length) },
			"Low-pass", { list = this.filters(tracks, lowPass, length) },
			"Short", { tracks.do { |t| ["aeg_decay_time", "aeg_release_time"].do { |name|
				var p = this.at("track/" ++ t ++ "/sound/" ++ name);
				seqtrak.get(p) !? { |v| list.add([p, v.min(shortest), length]) }
			} } },
			"Pumping", { list = this.pumping },
			{
				tracks.do { |t| this.ranges(t).do { |r| list.add([r[0], r[1], 0]) } };
				bends.add((number: n, tracks: tracks, to: if(names[n] == "Octave down") { -1 } { 1 }, start: now, length: if(n < 8) { length } { 6 }))
			});
		if(list.isEmpty) { ^false };
		active[n] = list.collect(_[0]);
		list.do { |a| mover.add(a[0], this.key(n), a[1], a[2]) };
		^true
	}

	end { |n|
		var bend = bends.detect { |b| b[\number] == n };
		bend !? { bends.remove(bend); this.bend(bend[\tracks]) };
		active.removeAt(n) !? { |list| list.do { |p| mover.cancel(p, this.key(n)); layers.release(p, this.key(n)) } }
	}

	filters { |tracks, place, length| ^tracks.select { |t| this.hasFilter(t) }.collect { |t| var p = this.filter(t); [p, seqtrak.valueOf(p).unnorm(place), length] } }

	// The newest one decides.
	bend { |tracks|
		var b = bends.reverse.detect { |b| b[\tracks] == tracks }, part;
		part = b !? { b[\to] * ((now - b[\start]) / b[\length].max(1)).clip(0, 1) } ? 0;
		tracks.do { |t| onBend.value(t - 1, (8192 + (part * 8192)).round.asInteger.min(16383)) }
	}

	tick {
		now = now + 1;
		bends.do { |b| if(now - b[\start] <= b[\length]) { this.bend(b[\tracks]) } }
	}

	// The last effect of the master is a compressor. It listens to the kick alone, and lets go again before the next beat.
	// No band is louder than without it, so there is no jump between the kicks.
	pumping {
		var type = this.compressor, tempo = (seqtrak.get(this.at("project/tempo")) ? 120).max(5), list = List.new, all = master.settings(type);
		if(all.any { |p| seqtrak.name(p).beginsWith("Side Chain Input") }.not) { ^list };
		list.add([this.at("master_effect/4/side_chain_part"), 0, 0]);
		list.add([this.at("master_effect/4/on_off"), 1, 0]);
		all.do { |p|
			var name = seqtrak.name(p), raw = seqtrak.get(p), to;
			to = raw !? { case
				{ name.beginsWith("Side Chain Input") } { this.closest(p, 6) }
				{ name.beginsWith("Side Chain") } { nil }
				{ name.contains("Threshold") } { this.closest(p, -24).min(raw) }
				{ name.contains("Ratio") } { this.closest(p, 5).max(raw) }
				{ name.contains("Attack") } { this.closest(p, 10) }
				{ name.contains("Release") } { this.closest(p, 36000 / tempo) }
				{ name.endsWith("Gain") } { this.closest(p, 0).min(raw) }
				{ name.beginsWith("Dry/Wet") } { seqtrak.valueOf(p).max } };
			to !? { list.add([p, to, 0]) }
		};
		^list
	}
	// The setting's value whose text is nearest to a number
	closest { |p, number|
		var v = seqtrak.valueOf(p), best, distance = inf;
		(v.min..v.max).do { |raw|
			var text = v.text(raw), d;
			if(text.any(_.isDecDigit)) { d = (text.asFloat - number).abs; if(d < distance) { distance = d; best = raw } }
		};
		^best
	}
}
