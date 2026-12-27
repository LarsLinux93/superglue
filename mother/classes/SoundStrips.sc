// Strips that change several settings of a track's sound, such as Boost and the macros. What they all need: they start
// at rest with every new sound, and nothing is changed until its own values could be read.
SoundStrips {
	var <seqtrak, <layers, resting, waiting;

	init { resting = Set.new; waiting = Set.new }

	// For each kind: its tracks, the strips of a track, the settings that have to be known, and what a strip does
	tracks { ^this.subclassResponsibility(thisMethod) }
	stripsOf { |t| ^this.subclassResponsibility(thisMethod) }
	paramsOf { |t| ^this.subclassResponsibility(thisMethod) }
	apply { |t| ^this.subclassResponsibility(thisMethod) }
	// Stop holding a setting without sending anything
	let { |p| layers.drop(p) }

	isKnown { |t| ^this.paramsOf(t).every { |p| seqtrak.get(p).notNil } }

	// A setting has arrived that something may have waited for.
	arrived { |p|
		if(waiting.isEmpty) { ^this };
		waiting.copy.do { |t| if(this.paramsOf(t).includes(p) and: { this.isKnown(t) }) { this.apply(t) } }
	}

	// Another sound: the patch before is gone, so nothing goes back there. The new one starts at rest, unless a movement goes on.
	newSound { |t|
		if(this.tracks.includes(t).not) { ^this };
		this.leave(t);
		SystemClock.sched(0.25, { if(seqtrak.isLoading.not) { this.begin(t); seqtrak.read(this.paramsOf(t)) }; nil })
	}
	// The same for all tracks, while another project is opened.
	newProject { this.tracks.do { |t| this.leave(t) } }
	// The SEQTRAK is asked for all watched settings then, those that play first.
	loaded { this.tracks.do { |t| this.begin(t) } }

	leave { |t|
		var list = this.paramsOf(t);
		resting.add(t); waiting.remove(t);
		list.do { |p| this.let(p) };
		seqtrak.unexpect(list);
		this.toRest(t)
	}
	toRest { |t| this.stripsOf(t).do { |p| if(layers.isHeld(p)) { layers.set(p, p.rest) } { seqtrak.store(p, p.rest) } } }
	begin { |t|
		if(resting.includes(t).not) { ^this };
		seqtrak.forget(this.paramsOf(t));    // Only now: gaps are read at once, before what plays
		resting.remove(t);
		if(this.isMoved(t)) { waiting.add(t) }
	}
	isMoved { |t| ^this.stripsOf(t).any { |p| seqtrak.get(p) != p.rest } }
}
