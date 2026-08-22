with obslib.observed; use obslib.observed;
with relib.engine; use relib.engine;
with System.Storage_Elements; use System.Storage_Elements;
with relib.ethernet;
with obslib.observer; use obslib.observer;

package relib.nic is
 	subtype Observer is Conditional_Data_Observer;
 	subtype Observed is Conditional_Data_Observed;

	subtype Address is ethernet.Address;
	subtype ProtocolNumber is ethernet.Protocol;

	type FrameBuffer is array (Positive range <>) of ethernet.Frame;

	type NIC is new Conditional_Data_Observed with record
		eng : Engine;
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
