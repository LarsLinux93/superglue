// One swipe on a strip, from touching it to letting go. All places are from 0 to 1.
//
// It moves a value from where it is, wherever the finger begins: finely at the bottom, faster in the top third.
// A setting with a middle, such as pan, stops there. To go past it, let go and swipe again. So one swipe along the
// whole strip always reaches the middle, or goes from there to the end.
Swipe {
	classvar <>fine = 0.7;     // speed in the lower two thirds. 1: the same everywhere, less: finer there and faster at the top
	classvar <>reach = 1.1;    // a little more than the whole way, as a finger seldom uses the very ends
	classvar <>free = 0.05;    // so far from the middle it is decided to which side a swipe goes that begins there
	var <place, <middle, side;

	*new { |place, middle| ^super.newCopyArgs(place, middle).init }
	init { side = middle !? { this.sideOf(place) } }

	sideOf { |x| ^if(absdif(x, middle) < 0.001) { 0 } { (x - middle).sign } }

	*turn { |steps| fine = (fine + (steps * 0.05)).clip(0.2, 1).round(0.05) }

	// How far the finger has moved the value at this height. Only the height counts and not the speed, so the way back
	// leads to the same value.
	*way { |height| ^fine * height + (9 * (1 - fine) * (height - (2 / 3)).max(0).squared) }

	// through: the middle doesn't stop it, and a swipe covers everything. For recording movements.
	move { |from, to, speed = 1, through = false|
		var step = this.class.way(to) - this.class.way(from) * reach * speed;
		if(middle.isNil) { ^place = (place + step).clip(0.0, 1.0) };
		if(through) { place = (place + step).clip(0.0, 1.0); side = this.sideOf(place); ^place };
		step = step * if(side == 0) { if(place + step > middle) { 1 - middle } { middle } } { if(side > 0) { 1 - middle } { middle } };
		place = (place + step).clip(if(side > 0) { middle } { 0.0 }, if(side < 0) { middle } { 1.0 });
		if(side == 0 and: { absdif(place, middle) > free }) { side = this.sideOf(place) };
		^place
	}
}
