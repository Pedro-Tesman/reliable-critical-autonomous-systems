with System.Storage_Elements; use System.Storage_Elements;
with obslib.observer; use obslib.observer;
with relib.ethernet;

generic
	type Engine is private;
package relib.nic is
 	subtype Observer is Conditional_Data_Observer;
 	subtype Observed is Conditionally_Data_Observed;

	subtype Address is ethernet.Address;
	subtype ProtocolNumber is ethernet.Protocol;

	type FrameBuffer is array (postive range <>) of ethernet.frame;

	type NIC is new ConditionalDataObserved with record
		BUFFER_SIZE : Positive;
		addr : Address;
		-- Statistics?
		buffer : FrameBuffer;
	end record;

	function send(self : NIC; dst : Address; prot : ProtocolNumber; data : Storage_array; size : Positive) return Integer;
	function receive(self : NIC; src : Address; prot : ProtocolNumber; data : Storage_Array; size : Positive) return Integer;

	function alloc (self : NIC; dst : Address; prot : ProtocolNumber; size : Positive) return access FrameBuffer;
	function send (self : NIC; buf : access FrameBuffer) return Integer;
	procedure free (self : NIC; buf : access FrameBuffer);
	function unmarshal (self : NIC; buf : access FrameBuffer; src : Address; dst : Address; data : Storage_Array; size : Positive) return Integer;

	procedure attach(self : NIC; obs : access Observer; prot : ProtocolNumber);
	procedure detach(self : NIC; obs : access Observer; prot : ProtocolNumber);
end relib.nic;
