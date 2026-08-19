with obslib.observer; use obslib.observer

generic
	type Channel is private;
package relib.Communicator is
	type Communicator is new ConcurrentObserver record
		-- channel, addr
	end record;
end relib.Communicator;
