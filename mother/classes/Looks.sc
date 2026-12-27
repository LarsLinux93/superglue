// The six pads of the VJ column: pads of the visuals' Custom mode that are switched on together, and where the eight
// controls of the VJ channel may go. Each press picks new values in these ranges, so a look never comes back exactly the same.
//
// These belong to the visuals "Glut". For other visuals, change the table.
Looks {
	classvar <>table;
	classvar <solos = #[0, 8, 16, 24];    // these pads choose which tracks strike: kick, snare to hats, percussion, synths. With none of them, all do
	var <strips, <>onPad, <>onStrip, <>onSet, <>onGet;    // the VJ controls. Functions: a pad, 0 to 31. A control's number and value for the visuals. A control and its new value. Returns a control's value
	var <current;    // the look that is on, or nil
	var <on, <known = false, <soloed = false, wanted;    // pads that are on, and whether that is certain

	*initClass {
		// Name, pads (0 = bottom left, 8 = the row above), and the range of each control, 0 to 127:
		// Force, Double, Kick pressure, Heat, Lag, Zoom, Hue, Shutter. A list inside a list means: one of these.
		table = [
			// Only kick and percussion, as a rising trail, in cool colours that the hue shifts
			["Sparse", [0, 4, 14, 16], [[40, 80], [0, 0], [30, 90], [40, 66], [0, 16], [0, 20], [0, 25], [0, 25]]],
			// Everything, mirrored left and right, with a halo
			["Main", [1, 4, 30], [[42, 58], [0, 0], [15, 50], [52, 62], [0, 0], [0, 8], [0, 10], [0, 0]]],
			// The same turned around: mirrored up and down, sweeping sideways and swaying, in copper
			["Variation", [6, 9, 12, 13], [[42, 58], [0, 0], [10, 40], [50, 64], [0, 0], [0, 24], [0, 40], [0, 0]]],
			// Echoes 3, 5 or 7 steps late and copies 5, 7 or 11 cells apart, on a wall that keeps moving. One colour per track
			["Odd length", [12, 21, 22], [[44, 58], [[26, 37, 58]], [20, 50], [54, 66], [[24, 40, 56]], [0, 10], [0, 127], [0, 0]]],
			// The heat stays and spreads. Copies would only fill the wall and make the visuals' flash guard hold the picture.
			["Dense", [3, 4, 12, 19], [[56, 76], [0, 0], [50, 80], [76, 90], [0, 8], [0, 0], [0, 12], [0, 0]]],
			// Short and hard: each track cuts its own window, the kick zooms
			["Fill", [5, 6, 18, 31], [[70, 100], [[0, 32]], [60, 110], [44, 62], [0, 0], [0, 12], [0, 60], [0, 0]]]
		];
	}

	*new { |strips| ^super.newCopyArgs(strips).init }
	init { on = IdentitySet.new; wanted = [] }

	// They are switched, not set. So all go off first, also those that were pressed in Custom mode.
	choose { |i|
		this.pads(i);
		table[i][2].do { |range, k|
			var v = if(range[0].isArray) { range[0].choose } { range[0].rrand(range[1]) };
			// A strip that is there already sends nothing, but the faders of Custom mode move the same things.
			if(onGet.value(strips[k]) == v) { onStrip.value(k, v) } { onSet.value(strips[k], v) }
		}
	}
	name { ^current !? { table[current][0] } }
	// Its pads. During solo with only the kick, whatever the look says about tracks.
	pads { |i|
		var was = soloed;
		this.allOff;
		table[i][1].do { |p| if(was.not or: { solos.includes(p).not }) { this.press(p) } };
		current = i;
		if(was) { soloed = true; wanted = solos.select { |p| table[i][1].includes(p) }; this.strike([0]) }
	}

	// --- which pads are on ---

	// The visuals don't tell, so every press is counted, also those in Custom mode.
	press { |p| onPad.value(p); this.pressed(p) }
	pressed { |p| if(on.includes(p)) { on.remove(p) } { on.add(p) } }
	cleared { on.clear; known = true; soloed = false; current = nil }

	// The visuals have no message of its own for that: a Shutter at 127 does it. Then it goes back to where it was.
	allOff {
		var value = onGet.value(strips[7]) ? 0;
		this.cleared;
		onStrip.value(7, 127);
		onStrip.value(7, value)
	}

	// For visuals that were restarted: they have all pads off.
	restore {
		var list = on.asArray.sort, was = [current, soloed];
		if(list.isEmpty) { ^this };
		this.allOff;
		list.do { |p| this.press(p) };
		current = was[0]; soloed = was[1]
	}

	// Only the kick strikes, everything else stays as it is. Afterwards the tracks that struck before do so again.
	solo { |flag|
		if(flag == soloed) { ^this };
		if(flag) {
			// Pads may be on from before superglue was started: begin from a known state.
			if(known.not) { if(on.isEmpty) { this.allOff } { this.restore } };
			wanted = solos.select { |p| on.includes(p) };
			this.strike([0])
		} { this.strike(wanted) };
		soloed = flag
	}
	strike { |list| solos.do { |p| if(on.includes(p) != list.includes(p)) { this.press(p) } } }
}
