// Stands in for the device: it answers, forgets its pads when the view changes, and remembers its lights.
APC64Simulator {
	var <apc, <log, <pads, <text, <daw = false, <>present = true;

	*new { |apc| ^super.newCopyArgs(apc).init }

	init { log = List.new; pads = 0 ! 64; text = Array.fill(2, ""); apc.send = { |bytes| if(present) { this.receive(bytes) } } }

	receive { |bytes|
		var b = Array.newFrom(bytes).collect { |x| x & 255 };
		log.add(b);
		case
		{ b == [16rF0, 16r7E, 16r7F, 6, 1, 16rF7] } {
			SystemClock.sched(0.002, { apc.sysexIn([16rF0, 16r7E, 0, 6, 2, 16r47, 16r53, 0, 16r19, 1, 2, 1, 6, 0, 0, 0, 0, 0, 48, 0, 16rF7]); nil })
		}
		{ b[0] == 16rF0 and: { b[4] == 16r1C } } { daw = b[7] == 1 }
		{ b[0] == 16rF0 and: { b[4] == 16r19 } } { pads = 0 ! 64 }
		{ b[0] == 16rF0 and: { b[4] == 16r10 } } { text[b[7]] = b.copyRange(8, b.size - 3).collect(_.asAscii).join }
		{ b[0] & 240 == 144 and: { b[1] < 64 } } { pads[b[1]] = b[2] }
	}

	// Its own view buttons.
	pressView { |number| pads = 0 ! 64; apc.sysexIn([16rF0, 16r47, 0, 16r53, 16r19, 0, 1, number, 16rF7]) }
}
