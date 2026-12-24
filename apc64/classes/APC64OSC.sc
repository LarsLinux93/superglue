// OSC access to an APC64. See the README for the addresses.
APC64OSC {
	classvar <>maxClients = 16;
	var <apc, clients, order, receive;

	*new { |apc| ^super.newCopyArgs(apc).init }

	init {
		clients = Dictionary.new; order = List.new;
		receive = { |msg, time, addr| this.receive(msg, addr) };
		thisProcess.addOSCRecvFunc(receive);
		apc.addDependant(this);
	}

	free { thisProcess.removeOSCRecvFunc(receive); apc.removeDependant(this) }

	receive { |msg, addr|
		var path = msg[0].asString, client;
		if(path.beginsWith("/apc64/").not) { ^this };
		path = path.drop(7);
		client = this.client(addr);
		case
		{ path == "watch" } { this.watch(client, msg.drop(1)) }
		{ path == "reply_port" } {
			if(msg[1].isNumber and: { msg[1].inclusivelyBetween(1024, 65535) }) { client[\addr] = NetAddr(addr.ip, msg[1].asInteger) }
		}
		{ msg.size > 1 } { apc.set(path, msg.drop(1), client) }
		{ this.sendValue(client, path.asSymbol, apc.get(path)) }
	}

	client { |addr|
		var key = addr.ip ++ ":" ++ addr.port;
		if(clients[key].isNil) {
			if(order.size >= maxClients) { clients.removeAt(order.removeAt(0)) };
			clients[key] = (addr: NetAddr(addr.ip, addr.port), watched: []);
			order.add(key)
		};
		^clients[key]
	}

	// Replaces the earlier list. Each path covers everything below it, and "/apc64" is all of it.
	watch { |client, paths|
		client[\watched] = paths.collect(_.asString).select(_.beginsWith("/apc64")).keep(32).collect { |p| p.drop(7) };
		apc.state.keys.asArray.do { |path| if(this.isWatched(client, path)) { this.sendValue(client, path, apc.get(path)) } }
	}

	isWatched { |client, path|
		path = path.asString;
		^client[\watched].any { |w| w.isEmpty or: { path == w } or: { path.beginsWith(w ++ "/") } }
	}

	sendValue { |client, path, values| values !? { client[\addr].sendMsg("/apc64/" ++ path, *values) } }

	update { |object, what, path, values, source|
		if(what == \value) {
			clients.do { |c| if(c !== source and: { this.isWatched(c, path) }) { this.sendValue(c, path, values) } }
		}
	}
}
