with obslib.observer; use obslib.observer;
with relib.Message; use relib.Message;

generic
	type Channel is private;
package relib.Communicator is
	subtype Buffer is Channel.Buffer;
	subtype Address is Channel.Address;

	type Communicator is new ConcurrentObserver with record
		-- channel, addr
		channel : Channel;
		addr	: Address;
	end record;

	function send(self : access Communicator; message : in Message) return Boolean;
	function receive(self : access Communicator; message : out Message) return Boolean;

	-- Private
end relib.Communicator;
