// Punch-ins that play the controls of the master channel in time with the beat, in ways that are hard to do by hand.
// They don't know which effects are loaded: a depth of 0 is where a control rests, 1 is its far end.
//
// Each is a function: count (ticks of the sequencer, 96 per bar), held (ticks since it began), part (0 to 1, how close a
// waiting launch is, or the first bar), dice (random numbers, new every time), rate (ticks: the length of a step, or of
// a whole round for the smooth ones). It returns a depth for each of the five knobs, then reverb, delay and insert
// effects of all tracks. nil: left alone.
MasterPunches {
	classvar <list;    // [name, usual rate, function]
	var <master, <layers, <rates, active, now = 0;

	*initClass {
		list = [
			// A wave runs through the knobs, reverb and delay, one step after the other.
			["Cascade", 6, { |count, held, part, dice, rate| var step = (count div: rate) - (count - held div: rate); 7.collect { |i| #[1, 0.5, 0.2][(step - i) % 7] ? 0 } ++ [nil] }],
			// Eight random steps that repeat. Every time it is pressed they are others.
			["Dice", 6, { |count, held, part, dice, rate|
				var step = (count div: rate) % 8;
				7.collect { |i| var d = dice[step * 7 + i]; if(d < if(i < 5) { 0.45 } { 0.75 }) { 0 } { d } } ++ [nil] }],
			// Every knob repeats after another number of steps, so they hardly ever meet in the same way.
			["Polyrhythm", 6, { |count, held, part, dice, rate| var step = count div: rate; #[3, 5, 7, 4, 6].collect { |n, i| if(step % n < #[1, 2, 2, 1, 2][i]) { 0.9 } { 0 } } ++ [nil, nil, nil] }],
			// Odd and even knobs take turns, deeper up to the end and twice as fast after each quarter of the way. The rate is the first speed.
			["Build", 24, { |count, held, part, dice, rate|
				var length = (rate >> (part * 4).floor.min(3).asInteger).max(3), first = (count div: length).even, depth = 0.3 + (0.7 * part);
				5.collect { |i| if(i.even == first) { depth } { 0 } } ++ [part * 0.8, part * 0.5, part * 0.6] }],
			// The knobs circle one after the other.
			["Swirl", 96, { |count, held, part, dice, rate| 5.collect { |i| (0.4 - (0.4 * cos(2pi * ((count div: 2 * 2 / rate) + (i / 5))))) * (held / 24).min(1) } ++ [nil, nil, nil] }],
			// Single steps are thrown into reverb or delay.
			["Throws", 6, { |count, held, part, dice, rate| var step = (count div: rate) % 16; (nil ! 5) ++ [#[2, 5, 10, 13].includes(step).binaryValue, #[3, 7, 11, 14, 15].includes(step).binaryValue, nil] }],
			// Two groups tip against each other in triplets: three times in two steps.
			["Seesaw", 12, { |count, held, part, dice, rate| var up = (count div: (rate * 2 div: 3)).even; 5.collect { |i| if(i.even == up) { 0.75 } { 0.1 } } ++ [if(up) { 0 } { 0.6 }, if(up) { 0.4 } { 0 }, nil] }],
			// Ramps that start over 1, 2, 3, 4 and 6 times per round.
			["Saws", 96, { |count, held, part, dice, rate| #[1, 2, 3, 4, 6].collect { |n| var length = (rate div: n).max(1); (if(length > 11) { count div: 2 * 2 } { count } % length) / length } ++ [nil, nil, nil] }]
		]
	}

	*new { |master, layers| ^super.newCopyArgs(master, layers).init }
	init { active = IdentityDictionary.new; rates = list.collect(_[1]) }

	controls { ^master.knobs ++ [master.reverb, master.delay, master.insert] }
	key { |n| ^("punch" ++ n).asSymbol }

	// length: the ticks up to its end
	begin { |n, length = 96|
		active[n] = (start: now, length: length.max(1), dice: { 1.0.rand } ! 56, rest: 5.collect { |k| master.knobPosition(k) });
		this.play(n)
	}
	end { |n|
		if(active.removeAt(n).isNil) { ^this };
		this.controls.do { |p| layers.release(p, this.key(n)) }
	}

	setRate { |n, ticks| rates[n] = ticks; if(active[n].notNil) { this.play(n) } }

	play { |n|
		var a = active[n], held;
		if(now < a[\start]) { a[\start] = now };    // the sequencer has started again
		held = now - a[\start];
		list[n][2].value(now, held, (held / a[\length]).min(1), a[\dice], rates[n]).do { |depth, i|
			var rest, far;
			if(depth.notNil) {
				rest = if(i < 5) { a[\rest][i] } { 0 };
				far = if(rest > 63) { 0 } { 127 };
				layers.hold(this.controls[i], this.key(n), (rest + (far - rest * depth)).round.asInteger)
			}
		}
	}

	tick { |count| now = count.max(0); active.keys.do { |n| this.play(n) } }
}
