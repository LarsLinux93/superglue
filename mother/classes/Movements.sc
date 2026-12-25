// Records how settings are moved and repeats that in time with the beat, as a layer above the normal value.
// A movement belongs to the setting itself, not to the control that moved it, so controls can be assigned freely.
//
// It repeats every 1, 2, 4 or 8 bars, whichever the recording fits into. Of a longer one the last 8 bars stay.
// Recording again replaces only the part that is played over.
Movements {
	classvar <lengths = #[96, 192, 384, 768], <>budget = 8;    // ticks; settings per tick, so notes aren't held up
	var <layers, <isPlaying, <armed, loops, takes, order, sent, now = 0;
	var <>onChange;    // called when a recording begins or ends, or a movement is removed

	*new { |layers, isPlaying| ^super.newCopyArgs(layers, isPlaying).init }
	init {
		armed = Set.new; loops = IdentityDictionary.new; takes = IdentityDictionary.new;
		sent = IdentityDictionary.new; order = List.new
	}

	trackOf { |p|
		var parts;
		if(p.isOwn) { ^p.track };
		parts = p.path.asString.split($/);
		^case { parts[2] == "track" } { parts[3].asInteger } { #["usb_in", "audio_in"].includesEqual(parts[2]) } { 12 }
	}
	has { |p| ^loops[p].notNil }
	length { |p| ^loops[p] !? { |l| l.size } }
	isRecording { |p| ^takes[p].notNil }
	isOn { |t| ^(loops.keys ++ takes.keys).any { |p| this.trackOf(p) == t } }    // has the track any movement?
	wants { |p| ^armed.includes(this.trackOf(p)) and: { isPlaying.value } }

	toggle { |t|
		if(armed.includes(t)) {
			armed.remove(t);
			takes.keys.select { |p| this.trackOf(p) == t }.do { |p| this.finish(p) }
		} { armed.add(t) };
		onChange.value
	}

	// A control moves p. Whoever calls this also holds the value, and calls finish when the control is let go.
	record { |p, raw|
		if(this.wants(p).not) { ^this };
		if(takes[p].isNil) { takes[p] = (start: now, values: List.new); onChange.value };
		this.fill(p);
		takes[p][\values].add(raw)
	}
	// One value per tick. Until the next one comes, the last one goes on.
	fill { |p, end|
		var take = takes[p], values = take[\values], count = (end ? now) - take[\start];
		if(values.size > count) { values.removeAt(values.size - 1); ^this };    // several in one tick: the last one counts
		while { values.size < count } { values.add(values.last) }
	}

	finish { |p, end|
		var take = takes[p], values, start, old = loops[p], length, loop;
		if(take.isNil) { ^this };
		end = end ? now;
		values = take[\values];
		while { (take[\start] + values.size) <= end } { values.add(values.last) };
		takes.removeAt(p);
		start = take[\start] + (values.size - lengths.last).max(0);
		values = values.keep(lengths.last.neg);
		length = lengths.detect { |l| l >= values.size }.max(old !? { old.size } ? 0);
		// What is only moved for a while rests before and after.
		loop = if(old.isNil) { if(p.momentary) { p.rest } { values.last } ! length } { old.wrapExtend(length) };
		values.do { |v, i| loop[(start + i) % length] = v };
		loops[p] = loop;
		if(order.includes(p).not) { order.add(p) };
		sent.removeAt(p);
		this.play(p);
		onChange.value
	}

	play { |p|
		// It can come from a stored moment, for a setting that nobody has looked at yet.
		if(layers.seqtrak.get(p).isNil) { ^this.ask([p]) };
		sent[p] = loops[p].wrapAt(now);
		layers.hold(p, \movement, sent[p])
	}
	// An effect setting only has a meaning together with its effect type.
	ask { |list| layers.seqtrak.read((list ++ list.collect(_.typeParam)).reject(_.isNil).select { |p| layers.seqtrak.get(p).isNil }) }

	// All movements as they are now, by setting. For a moment.
	copyAll { ^loops.collect(_.copy) }

	// Exactly these from now on: a moment was launched. Recordings that still run are dropped.
	replace { |new|
		takes.clear;
		loops.keys.reject { |p| new[p].notNil }.do { |p| this.remove(p) };
		new.keysValuesDo { |p, loop|
			if(loops[p] != loop) {
				loops[p] = loop.copy; sent.removeAt(p);
				if(order.includes(p).not) { order.add(p) };
				this.play(p)
			}
		};
		onChange.value
	}

	// The normal value comes back.
	remove { |p|
		takes.removeAt(p); loops.removeAt(p); sent.removeAt(p); order.remove(p);
		layers.release(p, \movement)
	}
	removeTrack { |t|
		var list = (loops.keys ++ takes.keys).select { |p| this.trackOf(p) == t };
		list.do { |p| this.remove(p) };
		if(list.notEmpty) { onChange.value };
		^list.notEmpty
	}
	// Another project: its settings have other values, so nothing is sent.
	forget {
		(loops.keys ++ takes.keys).do { |p| layers.drop(p) };
		loops.clear; takes.clear; sent.clear; order.clear;
		onChange.value
	}

	// Stopped: a master effect shouldn't stay on.
	pause { order.do { |p| if(p.momentary and: { sent[p] != p.rest }) { sent[p] = p.rest; layers.hold(p, \movement, p.rest) } } }

	// Whoever had to wait is first at the next tick.
	tick { |count|
		var used = 0;
		if(count < now) { takes.keys.do { |p| this.finish(p) } };    // the sequencer has started again
		now = count;
		if(isPlaying.value.not) { if(takes.notEmpty) { takes.keys.do { |p| this.finish(p) } }; ^this.pause };
		order.copy.do { |p|
			if(used < budget and: { loops[p].wrapAt(now) != sent[p] }) {
				used = used + 1;
				this.play(p);
				order.remove(p); order.add(p)
			}
		}
	}
}
