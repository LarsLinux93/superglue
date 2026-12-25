// Repeats held notes in time with a clock of 24 ticks per quarter note.
// Tap a rate to keep it, tap it again to turn it off. Hold it to use it only for that time.
NoteRepeat {
	classvar <rates, <>tap = 0.3;    // seconds
	var <play, <>isPlaying, <latched, pressed, notes, now = 0, origin = 0;

	*initClass {
		// Ticks per note from the bottom row (1/4) to the top (1/32): straight, triplet, dotted. nil: not a whole number.
		rates = [[24, 16, 36], [12, 8, 18], [6, 4, 9], [3, 2, nil]]
	}

	// play: a function that plays a note: track, note, velocity (0 = off). isPlaying: whether the sequencer runs.
	*new { |play, isPlaying| ^super.newCopyArgs(play, isPlaying).init }
	init { pressed = List.new; notes = List.new }

	rate { ^if(pressed.notEmpty) { pressed.last[0] } { latched } }

	press { |rate| pressed.add([rate, Main.elapsedTime]) }
	release { |rate|
		var p = pressed.detect { |p| p[0] == rate };
		if(p.isNil) { ^this };
		pressed.remove(p);
		if(Main.elapsedTime - p[1] < tap) { latched = if(latched == rate) { nil } { rate } }
	}

	// The caller plays the first hit itself, at once. The repeats then follow the beat.
	add { |key, track, note, velocity|
		// While the sequencer stands still there is no beat, so count from the first hit.
		if(notes.isEmpty) { origin = if(isPlaying.value) { 0 } { now } };
		this.remove(key);
		notes.add((key: key, track: track, note: note, velocity: velocity, last: now, sounds: true))
	}
	remove { |key| notes.removeAllSuchThat { |n| n[\key] == key } }
	// The key that was pressed last on a track.
	newest { |track| ^notes.reverse.detect { |n| n[\track] == track } !? { |n| n[\key] } }
	clear { pressed.clear; notes.clear }

	tick { |count|
		var rate = this.rate, done = List.new;
		if(count < now) { origin = 0; notes.do { |n| n[\last] = -1000 } };    // the sequencer has started
		now = count;
		if(rate.isNil) { ^this };
		notes.do { |n|
			if(n[\sounds] and: { count - n[\last] >= (rate div: 2) }) { n[\sounds] = false; play.value(n[\track], n[\note], 0) }
		};
		if(count - origin % rate != 0) { ^this };
		// If several pads play the same drum, only the last one repeats.
		notes.reverse.do { |n|
			var id = [n[\track], n[\note]];
			if(done.includesEqual(id).not) {
				done.add(id);
				// Not right after the first hit.
				if(count - n[\last] * 2 >= rate) {
					n[\last] = count; n[\sounds] = true;
					play.value(n[\track], n[\note], n[\velocity])
				}
			}
		}
	}
}
