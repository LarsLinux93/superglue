// Strip 8 on Volume, Pan and Sends: moves all drums or all synths while it is touched. Afterwards every track is
// back where it was, as this lies above the tracks' own values.
Groups {
	classvar names = #[\drums, \synths], tracks, paths;
	var <seqtrak, <layers, spaced, strips, start;

	*initClass { tracks = [(1..7), (8..11)]; paths = ["volume", "pan", "sound/reverb_send", "sound/variation_send"] }

	// spaced: a function that keeps some time between changes, see Master
	*new { |seqtrak, layers, spaced| ^super.newCopyArgs(seqtrak, layers, spaced).init }
	init {
		start = IdentityDictionary.new;
		strips = tracks.collect { |list, g|
			paths.collect { |path|
				var params = list.collect { |t| seqtrak.table.at("/seqtrak/track/" ++ t ++ "/" ++ path) }, own;
				own = OwnParam("/group/" ++ names[g] ++ "/" ++ path.split($/).last, 0, true, "%", { |raw|
					// -1 is at rest. 0 would be let go at once there, so everything is one higher on the way.
					spaced.value(own.path, raw + 1, { |v| this.move(own, params, path, v - 1) })
				}, { this.startOf(params, path) });
				if(path == "pan") { own.value.centred_(true).asText_({ |x|
					var n = (x * 2 - 1 * 100).round.asInteger;
					case { n == 0 } { "as they are" } { n < 0 } { n.neg.asString ++ "% left" } { n.asString ++ "% right" }
				}) };
				own.addTo(seqtrak);
				[own, params]
			}
		}
	}

	isOne { |p| ^p.path.asString.beginsWith("/group/") }
	at { |group, path| ^strips[group][paths.detectIndex { |x| x == path }][0] }

	// Where the strip is while nobody touches it: at the highest track, and in the middle for pan.
	startOf { |params, path| ^if(path == "pan") { 64 } { params.collect { |p| layers.below(p, \group) ? 0 }.maxItem } }

	move { |own, params, path, raw|
		var from;
		if(raw < 0) { start.removeAt(own); ^params.do { |p| layers.release(p, \group) } };
		if(start[own].isNil) { start[own] = this.startOf(params, path) };
		from = start[own];
		params.do { |p|
			layers.below(p, \group) !? { |v|
				var min = p.value.min, max = p.value.max;
				layers.hold(p, \group, case
					// Everything towards one side. The strip's middle is 60 to 67.
					{ path == "pan" } { if(raw < 64) { v - ((v - min) * (60 - raw).clip(0, 60) / 60) } { v + ((max - v) * (raw - 67).clip(0, 60) / 60) } }
					// The balance stays: the highest one is where the strip is, the others in proportion.
					{ from > 0 and: { raw <= from or: { path == "volume" } } } { v * raw / from }
					// Sends go up together until all are full, also those that were off.
					{ v + ((max - v) * (raw - from) / (127 - from)) }
				.clip(min, max).round.asInteger)
			}
		}
	}

	// Another project: nothing to put back.
	forget { start.clear; strips.flatten(1).do { |s| s[1].do { |p| layers.drop(p) }; layers.drop(s[0]); seqtrak.store(s[0], s[0].rest) } }
}
