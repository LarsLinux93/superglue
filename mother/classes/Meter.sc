// The level of the whole mix as a column of eight pads. The visualizer measures it.
// The height is the level. The colours show what it is made of: bass below, mids in the middle, highs at the top.
Meter {
	classvar <steps = #[1, 17, 33, 48, 64, 80, 96, 111];    // each pad is lit from this level on: 6 dB each, the top one ends at 0 dBFS
	classvar <colors = #[orange, green, cyan], <plain = #[green, green, green, green, green, yellow, yellow, orange];
	classvar <>timeout = 1, <>clipTime = 0.6;
	var <>onChange;    // it has to be drawn again
	var <>onReturn;    // the visualizer is there (again)
	var <level = 0, <alive = false, bands, heardAt, bandsAt, clippedAt, looking = true;

	*new { ^super.new.init }
	init {
		bands = [0, 0, 0];
		SystemClock.sched(0.2, { if(looking) { this.look; 0.2 } })
	}
	free { looking = false }

	// 0 to 127, from -48 to 0 dBFS. 127: it clips.
	level_ { |value|
		var returns = alive.not;
		heardAt = Main.elapsedTime; alive = true; level = value;
		if(value == 127) { clippedAt = heardAt };
		if(returns) { onReturn.value };
		onChange.value
	}
	// i: 0 to 2 for bass, mids and highs. They arrive before the level they belong to.
	band { |i, value| bands[i] = value; bandsAt = Main.elapsedTime }

	clips { ^clippedAt.notNil and: { Main.elapsedTime - clippedAt < clipTime } }

	// Without news it goes dark, so it doesn't stand still while the visualizer restarts.
	look {
		if(alive.not) { ^this };
		if(Main.elapsedTime - heardAt > timeout) { alive = false; level = 0; clippedAt = nil; ^onChange.value };
		if(clippedAt.notNil and: { this.clips.not }) { clippedAt = nil; onChange.value }
	}

	// The lights from the bottom to the top
	lights {
		var count = steps.count { |s| level >= s }, sum = bands.sum, known, list;
		known = sum > 0 and: { bandsAt.notNil } and: { Main.elapsedTime - bandsAt < timeout };
		list = 8.collect { |i|
			if(i >= count) { [\off] } {
				[if(known) { colors[[bands[0], bands[0] + bands[1]].count { |edge| (i + 0.5) / count >= (edge / sum) }] } { plain[i] }, \full]
			}
		};
		if(this.clips) { list[7] = [\white, \blink8] };
		^list
	}
}
