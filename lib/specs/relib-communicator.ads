with obslib.observer; use obslib.observer;
with relib.Message; use relib.Message;
with System;
with System.Storage_Elements;

generic
	type Channel is private;
package relib.Communicator is
	subtype Buffer is System.Storage_Elements.Storage_Array;
	subtype Address is System.Address;

	type Communicator is new ConcurrentObserver with record
		-- channel, addr
		channel : Channel;
		addr	: Address;
	end record;

--	function send(self : access Communicator; message : in Message) return Boolean;
--	function receive(self : access Communicator; message : out Message) return Boolean;

	-- Private
end relib.Communicator;
