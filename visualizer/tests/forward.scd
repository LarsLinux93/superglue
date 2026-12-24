// Plays pretend input from the SEQTRAK (source 1) and another device (source 2). Watch with: aseqdump -p "Midi Through"
// Only these may come out: note 60 on and off, controls 102 to 106.
( { try {
	MIDIClient.init(1, 1, verbose: false);
	VisualizerMIDI((isSeqtrak: { |self, source| source == 1 }));
	0.3.wait;
	[1, 2].do { |source|
		var note = 59 + source;
		MIDIIn.doNoteOnAction(source, 9, note, 87);
		MIDIIn.doNoteOffAction(source, 9, note, 0);
		[7, 74, 101, 102, 103, 104, 105, 106, 107].do { |n| MIDIIn.doControlAction(source, 0, n, n - 6) };
		MIDIIn.doBendAction(source, 0, 9000);
		MIDIIn.doTouchAction(source, 0, 50);
		MIDIIn.doProgramAction(source, 0, 3);
	};
	0.3.wait;
} { |e| e.reportError }; 0.exit }.fork(AppClock) )
