// OSC access to a Seqtrak. See the README for the addresses.
SeqtrakOSC {
	classvar <>maxClients = 16, <>maxWatched = 2000;
	var <seqtrak, clients, order, receive, reloads;

	*new { |seqtrak| ^super.newCopyArgs(seqtrak).init }

	init {
		clients = Dictionary.new; order = List.new; reloads = Dictionary.new;
		receive = { |msg, time, addr| this.receive(msg, addr) };
		thisProcess.addOSCRecvFunc(receive);
		seqtrak.addDependant(this);
	}

	free { thisProcess.removeOSCRecvFunc(receive); seqtrak.removeDependant(this) }

	receive { |msg, addr|
		var path = msg[0].asString, client;
		if(path.beginsWith("/seqtrak/").not) { ^this };
		client = this.client(addr);
		case
		{ path == "/seqtrak/watch" } { this.watch(client, msg.drop(1)) }
		{ path == "/seqtrak/reply_port" } {
			if(msg[1].isNumber and: { msg[1].inclusivelyBetween(1024, 65535) }) {
				client.addr = NetAddr(addr.ip, msg[1].asInteger)
			}
		}
		{ msg.size > 1 } { this.set(client, path, msg[1]) }
		{ this.ask(client, path) }
	}

	client { |addr|
		var key = addr.ip ++ ":" ++ addr.port;
		if(clients[key].isNil) {
			if(order.size >= maxClients) { clients.removeAt(order.removeAt(0)) };
			clients[key] = (addr: NetAddr(addr.ip, addr.port), watched: IdentitySet.new);
			order.add(key)
		};
		^clients[key]
	}

	// The pages that are open. Replaces the earlier list: known values are sent at once, then all are read.
	watch { |client, paths|
		var list = paths.collect { |p| seqtrak.table.under(p) }.flatten(1);
		if(list.size > maxWatched) {
			client.addr.sendMsg("/seqtrak/error", "too many parameters, watch less at once");
			^this
		};
		client.watched = IdentitySet.newFrom(list);
		seqtrak.cancelReads { |p| this.isWatched(p) };
		list.do { |p| if(seqtrak.get(p).notNil) { this.sendValue(client, p) } };
		seqtrak.read(list)
	}

	isWatched { |p| ^clients.any { |c| c.watched.includes(p) } }

	set { |client, path, value|
		var p, used, norm = path.endsWith("/norm");
		p = seqtrak.table.at(if(norm) { path.drop(-5) } { path });
		if(p.isNil) { ^this };
		used = if(norm) { seqtrak.setNorm(p, value, client) } { seqtrak.set(p, value, client) };
		// Out of range or not possible: show the sender what is really there.
		if(used.isNil or: { norm.not and: { value.isNumber } and: { used != value } }) {
			if(seqtrak.get(p).notNil) { this.sendValue(client, p) }
		}
	}

	// A path without a value asks once.
	ask { |client, path|
		var p = seqtrak.table.at(path);
		if(p.isNil) { ^this };
		if(seqtrak.get(p).notNil) { this.sendValue(client, p) } {
			client.asked = client.asked ?? { IdentitySet.new };
			client.asked.add(p);
			seqtrak.read([p] ++ (p.typeParam !? { |t| if(seqtrak.get(t).isNil) { [t] } } ? []))
		}
	}

	// textOnly: for the control that is being moved, so it doesn't fight the finger.
	sendValue { |client, p, textOnly = false|
		var path = p.path.asString, norm;
		if(p.isText) { client.addr.sendMsg(path, seqtrak.get(p)); ^this };
		if(textOnly.not) {
			client.addr.sendMsg(path, seqtrak.get(p));
			norm = seqtrak.norm(p);
			norm !? { client.addr.sendMsg(path ++ "/norm", norm.asFloat) };
			if(p.effectNumber > 0) { client.addr.sendMsg(path ++ "/name", seqtrak.name(p)) }
		};
		client.addr.sendMsg(path ++ "/text", seqtrak.text(p))
	}

	update { |object, what, p, raw, source|
		switch(what,
			\value, {
				clients.do { |c|
					var asked = c.asked.notNil and: { c.asked.includes(p) };
					if(asked) { c.asked.remove(p) };
					if(asked or: { c.watched.includes(p) } or: { c === source }) { this.sendValue(c, p, c === source) }
				}
			},
			\reload, { this.reload(p) }
		)
	}

	// Many knob messages in a row lead to one reading, shortly after the last.
	reload { |path|
		var stamp = Main.elapsedTime;
		reloads[path] = stamp;
		SystemClock.sched(0.2, {
			if(reloads[path] == stamp) {
				reloads.removeAt(path);
				this.readAgain(path)
			};
			nil
		})
	}

	readAgain { |path|
		var list = seqtrak.table.under(path);
		seqtrak.read(list.select { |p| this.isWatched(p) and: { p.path.asString.beginsWith("/seqtrak/live").not } });
		seqtrak.forget(list.reject { |p| this.isWatched(p) })
	}
}
