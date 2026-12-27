// One control for each drum track that pushes its EQ to what suits the kind of sound. At 0 the sound is as in its patch.
//
// The EQ of a patch often repairs something, so each band is treated by what the patch does with it:
//     raised: raised further, at its own frequency
//     cut:    left alone
//     flat:   the values below. Its frequency can be moved, as nobody hears that of a flat band
// All of it is held above the patch's own values, see Layers.
Boost {
	classvar <>table, <>more = 4;    // more: dB for a raised band without a value in the table
	var <seqtrak, <layers, <controls, bands, <watched, resting, waiting;    // watched: its settings, which have to be read again when they may have changed

	*initClass {
		// For each drum track: low, mid and high, as [Hz, dB] with the strip at its top.
		// The frequencies come from 555 drum patches, sorted by kind of sound. The gains are a choice.
		table = [
			[[50, 6], [437, -3], [2481, 3]],     // kick: deep, less boxy, click
			[nil, [368, 3], [5017, 5]],          // snare: body
			[nil, [1021, 5], [5017, 3]],         // clap
			[nil, [3509, 4], [7951, 4]],         // hats
			[nil, [3509, 4], [7951, 4]],
			[nil, [1741, 4], [5017, 4]],         // percussion
			[nil, [1234, 4], [5017, 3]]
		]
	}

	*new { |seqtrak, layers| ^super.newCopyArgs(seqtrak, layers).init }

	init {
		bands = table.collect { |row, i|
			#[low, mid, high].collect { |b, k|
				var at = { |n| seqtrak.table.at("/seqtrak/track/%/sound/3bandeq_%_%".format(i + 1, b, n)) }, freq = at.("frequency"), v = row[k];
				(freq: freq, gain: at.("gain"), hz: v !? { this.nearest(freq, v[0]) }, db: v !? { v[1] })
			}
		};
		watched = IdentitySet.newFrom(this.params); resting = Set.new; waiting = Set.new;
		controls = table.collect { |row, i| OwnParam("/boost/" ++ (i + 1), i + 1, false, "%", { this.apply(i + 1) }).addTo(seqtrak) }
	}

	// The control of a track, or nil
	at { |t| ^if(t <= controls.size) { controls[t - 1] } }
	params { ^bands.flat.collect { |b| [b[\freq], b[\gain]] }.flat }
	paramsOf { |t| ^bands[t - 1].collect { |b| [b[\freq], b[\gain]] }.flat }

	nearest { |p, hz|
		var hertz = { |raw| p.value.text(raw).replace(",", "").asFloat };
		^(p.value.min..p.value.max).minItem { |raw| absdif(hertz.(raw), hz) }
	}

	// What a band becomes at the top of the strip: [frequency or nil for the patch's own, dB], or nil to leave it alone
	aim { |b|
		var own = layers.normal(b[\gain]) * b[\gain].value.scale + b[\gain].value.offset;
		^case
		{ own > 0 } { [nil, if((b[\db] ? 0) > 0) { b[\db] } { more }] }
		{ own < 0 } { nil }
		{ b[\db] !? { [b[\hz], b[\db]] } }
	}

	apply { |t|
		var amount = seqtrak.get(this.at(t)) / 127;
		if(resting.includes(t)) { ^waiting.add(t) };
		if(amount == 0) { waiting.remove(t); ^this.release(t) };
		if(this.paramsOf(t).any { |p| seqtrak.get(p).isNil }) { waiting.add(t); ^seqtrak.read(this.paramsOf(t)) };
		waiting.remove(t);
		bands[t - 1].do { |b|
			var aim = this.aim(b);
			if(aim.isNil) { this.releaseBand(b) } {
				// The frequency first, while the band is still flat
				if(aim[0].notNil) { layers.hold(b[\freq], \boost, aim[0]) } { layers.release(b[\freq], \boost) };
				layers.hold(b[\gain], \boost, b[\gain].value.clip(layers.normal(b[\gain]) + (aim[1] * amount / b[\gain].value.scale)))
			}
		}
	}
	releaseBand { |b| layers.release(b[\gain], \boost); layers.release(b[\freq], \boost) }
	release { |t| bands[t - 1].do { |b| this.releaseBand(b) } }

	// A setting has arrived that something may have waited for.
	arrived { |p|
		if(waiting.isEmpty or: { watched.includes(p).not }) { ^this };
		waiting.copy.do { |t| if(this.paramsOf(t).includes(p) and: { this.paramsOf(t).every { |x| seqtrak.get(x).notNil } }) { this.apply(t) } }
	}

	// Another sound: the patch before is gone, so nothing goes back there. The new one starts at 0, unless a movement goes on.
	// Until its own values can be read, nothing is changed.
	newSound { |t|
		if(this.at(t).isNil) { ^this };
		this.leave(t);
		SystemClock.sched(0.25, { if(seqtrak.isLoading.not) { this.begin(t); seqtrak.read(this.paramsOf(t)) }; nil })
	}
	// The same for all tracks, while another project is opened.
	newProject { controls.size.do { |i| this.leave(i + 1) } }
	// The SEQTRAK is asked for all watched settings then, those that play first.
	loaded { controls.size.do { |i| this.begin(i + 1) } }

	leave { |t|
		var p = this.at(t), list = this.paramsOf(t);
		resting.add(t); waiting.remove(t);
		list.do { |x| layers.drop(x) };
		seqtrak.unexpect(list);
		if(layers.isHeld(p)) { layers.set(p, 0) } { seqtrak.store(p, 0) }
	}
	begin { |t|
		if(resting.includes(t).not) { ^this };
		seqtrak.forget(this.paramsOf(t));    // Only now: gaps are read at once, before what plays
		resting.remove(t);
		if(seqtrak.get(this.at(t)) > 0) { waiting.add(t) }
	}
}
