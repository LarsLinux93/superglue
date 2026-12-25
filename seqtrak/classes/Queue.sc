// First in, first out. SuperCollider can lose entries of a long List when others are removed before them: its garbage
// collector looks at such a list in parts, and misses what is moved meanwhile. Here nothing is ever moved.
SeqtrakQueue {
	var items, first = 0;

	*new { |list| ^super.new.init(list) }
	init { |list| items = List.newFrom(list ? []) }

	add { |item| items.add(item) }
	next {
		var item = items[first];
		if(item.isNil) { ^nil };
		first = first + 1;
		if(first == items.size) { items = List.new; first = 0 };
		if(first > 500) { items = List.newFrom(this.asArray); first = 0 };    // a new list instead of moving
		^item
	}
	asArray { ^items.asArray.drop(first) }
	size { ^items.size - first }
	isEmpty { ^this.size == 0 }
	notEmpty { ^this.size > 0 }
}
