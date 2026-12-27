// What a raw number means: its range, its text and its place between 0 and 1.
SeqtrakValue {
	var <min, <max, <kind, <scale, <offset, <unit, <labels, <allowed, <name;
	var <sliders;    // for an effect setting: which of the SEQTRAK's three effect sliders move it, 1 to 3

	// c: the columns "min max kind scale offset unit table labels allowed", for effect settings also "sliders"
	*new { |c, tables, name = ""| ^super.new.init(c, tables, name) }

	init { |c, tables, argName|
		name = argName;
		min = c[0].asInteger; max = c[1].asInteger; kind = c[2].asSymbol;
		scale = c[3].asFloat; offset = c[4].asFloat; unit = c[5];
		labels = if(c[6].notEmpty) { tables[c[6].asSymbol] };
		if(c[7].notEmpty) {
			labels = IdentityDictionary.new;
			c[7].split($|).do { |item|
				var at = item.indexOf($=);
				labels[item.keep(at).asInteger] = item.drop(at + 1)
			}
		};
		sliders = if((c[9] ? "").isEmpty) { [] } { c[9].split($;).collect(_.asInteger) };
		if(c[8].notEmpty) { allowed = c[8].split($|).collect { |r| r.split($-).collect(_.asInteger) } };
	}

	// The nearest raw value the device accepts.
	clip { |raw|
		var best;
		raw = raw.clip(min, max).round.asInteger;
		if(allowed.isNil) { ^raw };
		allowed.do { |r|
			var near = raw.clip(r[0], r[1]);
			if(best.isNil or: { absdif(near, raw) < absdif(best, raw) }) { best = near }
		};
		^best
	}

	norm { |raw| ^if(max > min) { (raw - min / (max - min)).clip(0.0, 1.0) } { 0.0 } }
	unnorm { |norm| ^this.clip(norm.clip(0.0, 1.0) * (max - min) + min) }

	text { |raw|
		var label = labels !? { labels[raw] };
		if(label.notNil) { ^label };
		^switch(kind,
			\number, { this.numberText(raw) },
			\note, { ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"][raw % 12] ++ (raw.div(12) - 2) },
			\pan, { this.sideText(raw, "L", "R", "C") },
			\balance, { var s = unit.split($,); this.sideText(raw, s[0], s[1], s[0] ++ "=" ++ s[1]) },
			{ raw.asString }
		)
	}

	sideText { |raw, left, right, middle|
		^case { raw < 64 } { left ++ (64 - raw) } { raw > 64 } { right ++ (raw - 64) } { middle }
	}

	numberText { |raw|
		var number = raw * scale + offset;
		var digits = if(scale.frac == 0 and: { offset.frac == 0 }) { 0 } { if(scale < 0.1) { 2 } { 1 } };
		number = if(digits == 0) { number.round.asInteger } { number.round(0.1 ** digits) };
		^if(unit.isEmpty) { number.asString } { number.asString + unit }
	}
}

// One address on the device, such as the volume of track 5.
SeqtrakParam {
	var <path, <address, <size, <encoding, <writable, <slot, <effectNumber, <value;
	var <>typeParam;      // the parameter that holds the effect type, for effect parameters
	var <>siblings;       // for an effect type: everything that changes with it

	*new { |path, address, size, encoding, writable, slot, effectNumber, value|
		^super.newCopyArgs(path, address, size, encoding, writable, slot, effectNumber, value)
	}

	isEffectType { ^value.kind == \effect_type }
	isText { ^value.kind == \string }
	isOwn { ^false }    // true for settings that others add, which aren't on the device
	momentary { ^false }
	addressBytes { ^[address >> 16, address >> 8 & 127, address & 127] }
	printOn { |stream| stream << "SeqtrakParam(" << path << ")" }

	encode { |v|
		^switch(encoding,
			\u7, { [v] }, \bitfield7, { [v] },
			\u14_7bit, { [v >> 7, v & 127] }, \pair_msb_lsb, { [v >> 7, v & 127] },
			\u8_nibbles, { [v >> 4, v & 15] },
			\u16_nibbles, { [v >> 12, v >> 8 & 15, v >> 4 & 15, v & 15] },
			\u24_7bit, { [v >> 21, v >> 14 & 127, v >> 7 & 127, v & 127] },
			\packed_8to7, {
				// One byte with the top bits, then up to 7 bytes. Only ASCII is written, so the top bits are 0.
				var chars = v.ascii, bytes = List.new;
				while { bytes.size < size } {
					bytes.add(if(bytes.size % 8 == 0) { 0 } { if(chars.isEmpty) { 0 } { var c = chars[0]; chars = chars.drop(1); c } })
				};
				bytes.asArray
			}
		)
	}

	decode { |b|
		^switch(encoding,
			\u7, { b[0] }, \bitfield7, { b[0] },
			\u14_7bit, { b[0] << 7 | b[1] }, \pair_msb_lsb, { b[0] << 7 | b[1] },
			\u8_nibbles, { b[0] << 4 | b[1] },
			\u16_nibbles, { b[0] << 12 | (b[1] << 8) | (b[2] << 4) | b[3] },
			\u24_7bit, { b[0] << 21 | (b[1] << 14) | (b[2] << 7) | b[3] },
			\packed_8to7, {
				var text = String.new, end = false;
				b.clump(8).do { |group|
					group.drop(1).do { |c, j|
						c = c | (group[0] >> (6 - j) & 1 << 7);
						if(c == 0) { end = true };
						if(end.not) { text = text.add((if(c > 127) { c - 256 } { c }).asAscii) }
					}
				};
				text
			}
		)
	}

	// Whether the last of these bytes is the zero after a text. Every 8th byte holds the top bits of the next 7.
	endsText { |bytes|
		var i = bytes.size - 1;
		^i % 8 > 0 and: { bytes[i] == 0 } and: { bytes[i - (i % 8)] >> (7 - (i % 8)) & 1 == 0 }
	}

	maxChars { ^size - (size / 8).ceil.asInteger }
}

// Every parameter, read from data/. It knows nothing about MIDI or OSC.
SeqtrakTable {
	var <params, byPath, byAddress, groups, folders, controls, effectTypes, effectLists, tables, <slotTypes;

	*dataFolder { ^this.filenameSymbol.asString.dirname.dirname +/+ "data" }
	*new { |folder| ^super.new.init(folder ? this.dataFolder) }

	init { |folder|
		// getLine and findAll are much faster than split, which matters on the box.
		var rows = { |name|
			var list = List.new;
			File.use(folder +/+ name, "r") { |f|
				var line;
				while { (line = f.getLine(4096)).notNil } {
					if(line.notEmpty and: { line[0] != $# }) {
						var from = 0;
						list.add((line.findAll("\t") ? []).collect { |at|
							var field = if(at > from) { line.copyRange(from, at - 1) } { "" };
							from = at + 1;
							field
						}.add(line.drop(from)))
					}
				}
			};
			list
		};
		tables = IdentityDictionary.new; effectTypes = IdentityDictionary.new; effectLists = IdentityDictionary.new;
		byPath = IdentityDictionary(32768); byAddress = IdentityDictionary(32768);
		params = List(16384); controls = IdentityDictionary.new; groups = Dictionary.new;
		rows.("labels.tsv").do { |c|
			var name = c[0].asSymbol;
			tables[name] ?? { tables[name] = IdentityDictionary.new };
			tables[name][c[1].asInteger] = c[2]
		};
		rows.("effect_parameters.tsv").do { |c|
			var list = c[0].asInteger;
			effectLists[list] ?? { effectLists[list] = IdentityDictionary.new };
			effectLists[list][c[1].asInteger] = SeqtrakValue(c.copyRange(3, 12), tables, c[2])
		};
		rows.("effect_types.tsv").do { |c|
			effectTypes[c[0].asInteger] = (name: c[1], slots: c[2].split($|).collect(_.asSymbol),
				main: c[3].asInteger, send: c[4].asInteger)
		};
		slotTypes = IdentityDictionary.new;
		[\single, \send, \master1, \master2, \master3, \master4].do { |slot|
			slotTypes[slot] = effectTypes.keys.select { |k| effectTypes[k][\slots].includes(slot) }.asArray.sort
		};
		(rows.("parameters.tsv") ++ rows.("live.tsv")).do { |c| this.addRow(c) };
		params.do { |p| if(p.isEffectType) { this.linkEffect(p) } };
		folders = IdentitySet.new;
		params.do { |p|
			var folder = p.path.asString.dirname;
			while { folder.size > 1 and: { folders.includes(folder.asSymbol).not } } {
				folders.add(folder.asSymbol);
				folder = folder.dirname
			}
		};
		rows.("controls.tsv").do { |c|
			controls[c[1].asInteger << 7 | c[0].asInteger] = [c[2] == "=", c[3]]
		};
	}

	addRow { |c|
		var value = SeqtrakValue(c.copyRange(10, 18), tables);
		var vars = if(c[3].isEmpty) { [] } { c[3].split($|).collect { |v|
			var f = v.split($,);
			(name: "{" ++ f[0] ++ "}", step: f[1].asInteger, shown: f[2].asInteger, values: f[3].split($;).collect(_.asInteger))
		} };
		var expand = { |i, path, mid, slot|
			if(i == vars.size) {
				var p = SeqtrakParam(path.asSymbol, c[1].asInteger << 16 | (mid << 8) | c[4].asInteger, c[5].asInteger,
					c[6].asSymbol, c[7] == "rw", slot.asSymbol, c[9].asInteger, value);
				params.add(p); byPath[p.path] = p; byAddress[p.address] = p
			} {
				vars[i][\values].do { |x|
					var shown = x + vars[i][\shown];
					expand.(i + 1, path.replace(vars[i][\name], shown.asString), x * vars[i][\step] + mid,
						if(slot == "master") { slot ++ shown } { slot })
				}
			}
		};
		expand.(0, c[0], c[2].asInteger, c[8]);
	}

	linkEffect { |type|
		var base = type.path.asString.dirname ++ "/";
		type.siblings = [byPath[(base ++ "template_number").asSymbol]]
			++ (1..24).collect { |n| byPath[(base ++ "parameter/" ++ n).asSymbol] };
		type.siblings = type.siblings.reject(_.isNil);
		type.siblings.do { |p| if(p.effectNumber > 0) { p.typeParam = type } };
	}

	at { |path| ^byPath[path.asSymbol] }
	// A setting that isn't on the device. It is only found by its own path.
	add { |p| byPath[p.path] = p }
	atAddress { |address| ^byAddress[address] }

	// Everything below a path, such as "/seqtrak/track/8/sound". Empty if there is nothing.
	// * stands for every number: "/seqtrak/track/*/volume".
	under { |path|
		var prefix, found, star;
		path = path.asString;
		star = path.indexOf($*);
		if(star.notNil) {
			if(path.occurrencesOf($*) > 2) { ^[] };
			^(1..24).collect { |n| this.under(path.keep(star) ++ n ++ path.drop(star + 1)) }.flatten(1)
		};
		byPath[path.asSymbol] !? { |p| ^[p] };
		if(folders.includes(path.asSymbol).not) { ^[] };
		groups[path] !? { |g| ^g };
		prefix = path ++ "/";
		found = params.select { |p| p.path.asString.beginsWith(prefix) }.asArray;
		groups[path] = found;
		^found
	}

	// [true, path of the parameter] or [false, path to read again]; nil if the control means nothing.
	control { |channel, number| ^controls[channel << 7 | number] }

	effectName { |raw| ^effectTypes[raw] !? { |t| t[\name] } ? "" }

	// What an effect parameter means under this type; nil if the type doesn't use it.
	effectValue { |param, type|
		var t = effectTypes[type], list;
		if(t.isNil) { ^nil };
		list = effectLists[if(param.slot == \send) { t[\send] } { t[\main] }];
		^list !? { list[param.effectNumber] }
	}
}
