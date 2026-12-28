// Who decides a setting: at the bottom its normal value, above it whatever is held, by a key such as \pad.
// A recorded movement lies directly above the normal value, below everything that is held.
// When a held value is released, the one below comes back. Works on settings, whatever control moves them.
// Instead of a value, a function can be held: it gets the value below and returns its own, so it adds to that.
Layers {
	var <seqtrak, base, over, sent;

	*new { |seqtrak| ^super.newCopyArgs(seqtrak).init }
	init { base = IdentityDictionary.new; over = IdentityDictionary.new; sent = IdentityDictionary.new }

	isHeld { |p| ^over[p].notNil }
	normal { |p| ^if(this.isHeld(p)) { base[p] } { seqtrak.get(p) } }

	// Who decides now, or nil
	top { |p| ^over[p] !? { |list| if(list.isEmpty) { nil } { list.last[0] } } }
	// The value that applies without this key and what lies above it
	below { |p, key|
		var list = over[p], i;
		if(list.isNil) { ^seqtrak.get(p) };
		i = list.detectIndex { |item| item[0] == key } ? list.size;
		^this.upTo(p, i)
	}
	// The value of the lowest n of what is held
	upTo { |p, n| var v = base[p]; over[p].do { |item, i| if(i < n) { v = item[1].value(v) } }; ^v }

	// Changes the normal value. It is heard once nothing is held any more.
	set { |p, raw| if(this.isHeld(p)) { base[p] = raw } { seqtrak.setNow(p, raw, this) } }

	hold { |p, key, raw|
		var item;
		if(seqtrak.get(p).isNil) { ^this };
		if(this.isHeld(p).not) { base[p] = seqtrak.get(p); over[p] = List.new };
		item = over[p].detect { |i| i[0] == key };
		if(item.isNil) { if(key == \movement) { over[p].addFirst([key, raw]) } { over[p].add([key, raw]) } } { item[1] = raw };
		this.send(p)
	}

	release { |p, key|
		var item = over[p] !? { over[p].detect { |i| i[0] == key } };
		if(item.isNil) { ^this };
		over[p].remove(item);
		this.send(p)
	}

	// The held value becomes the normal one.
	keep { |p, key|
		var item = over[p] !? { over[p].detect { |i| i[0] == key } };
		item !? { base[p] = item[1].value(base[p]); this.release(p, key) }
	}

	send { |p|
		var raw;
		if(over[p].isEmpty) {
			raw = base[p];
			over.removeAt(p); base.removeAt(p); sent.removeAt(p);
			seqtrak.setNow(p, raw, this);
			// A lost message must not leave a held sound or effect behind.
			if(["/sound/", "effect", "/dx/"].any { |s| p.path.asString.contains(s) }) { seqtrak.expect(p) }
		} { sent[p] = seqtrak.setNow(p, this.upTo(p, over[p].size), this) }
	}

	// Someone else sets it from now on.
	drop { |p| over.removeAt(p); base.removeAt(p); sent.removeAt(p) }

	// Everything back to its normal value, one after the other, as there can be many. Our own controls first: they put things back too.
	releaseAll {
		[true, false].do { |own|
			over.keys.select { |p| p.isOwn == own }.do { |p| var raw = base[p]; this.drop(p); seqtrak.set(p, raw, this); seqtrak.expect(p) }
		}
	}

	// Another project: whatever is let go from now on does nothing.
	dropAll { over.clear; base.clear; sent.clear }

	// Only this key ends, and nothing is sent: what was there is gone anyway.
	forget { |p, key|
		over[p] !? { |list| list.removeAllSuchThat { |i| i[0] == key }; if(list.isEmpty) { this.drop(p) } }
	}

	// Changed elsewhere while it is held: that is the new normal value. But not if it's only our own coming back,
	// or what is there because our own got lost.
	changedElsewhere { |p, raw, source| if(source !== this and: { this.isHeld(p) } and: { raw != sent[p] } and: { seqtrak.readingBack.not }) { base[p] = raw } }
}

// Moves settings over time, in ticks of the clock. Without a key it moves the normal value, with one a held value.
Mover {
	classvar <>budget = 8;    // settings per tick, so notes and other messages aren't held up
	var <layers, moves, <now = 0;

	*new { |layers| ^super.newCopyArgs(layers).init }
	init { moves = List.new }

	// home: the value it goes away from only for now. Then it waits at the end until someone decides.
	add { |p, key, to, length, home|
		var from = if(key.isNil) { layers.normal(p) } { layers.seqtrak.get(p) };
		this.cancel(p, key);
		if(from.isNil) { ^this };
		if(length < 1) { ^this.put(p, key, to) };
		moves = moves.add((param: p, key: key, from: from, to: to, start: now, length: length, last: from, home: home))
	}

	put { |p, key, raw| if(key.isNil) { layers.set(p, raw) } { layers.hold(p, key, raw) } }
	find { |p, key| ^moves.detect { |m| m[\param] === p and: { m[\key] == key } } }
	cancel { |p, key| this.find(p, key) !? { |m| moves = moves.reject { |x| x === m } } }
	home { |p| ^this.find(p) !? { |m| m[\home] } }
	// The normal value a setting really has while it moves, or nil.
	target { |p| ^this.find(p) !? { |m| m[\home] ? m[\to] } }
	isEmpty { ^moves.isEmpty }

	// Whoever had to wait is first at the next tick. The end is always on time.
	tick {
		var count = 0, waited = List.new, moved = List.new;
		now = now + 1;
		moves.do { |m|
			var used = false, part = (now - m[\start] / m[\length]).min(1), raw = (m[\from] + (m[\to] - m[\from] * part)).round.asInteger;
			if(raw != m[\last] and: { part == 1 or: { count < budget } }) {
				count = count + 1; m[\last] = raw; used = true;
				this.put(m[\param], m[\key], raw)
			};
			if(part < 1 or: { m[\home].notNil }) { if(used) { moved.add(m) } { waited.add(m) } }
		};
		moves = waited ++ moved    // a new list, see SeqtrakQueue
	}
}
