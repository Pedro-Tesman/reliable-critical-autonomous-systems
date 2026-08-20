with obslib.observer; use obslib.observer;
with obslib.observed; use obslib.observed;

generic
	type NIC is private;
package relib.protocol is

	-- static const typename NIC::Protocol_Number PROTO = Traits<Protocol>::ETHERNET_PROTOCOL_NUMBER; ?????

	subtype Buffer is NIC.Buffer;
	subtype Address is NIC.Address;

	-- tf is typedef XXX Port;

	subtype Observer is ConditionalDataObserver;
	subtype Observed is ConditionalDataObserved;

	type Header is null record; -- @TODO

	type Protocol is new NIC.Observer with record
		MTU : Natural := NIC.MTU - Header'size;
		-- Data[MTU]
	end record;

	function alloc (self : Protocol; dst : Address; prot : ProtocolNumber; size : Positive) return access FrameBuffer;
	function send (self : Protocol; from : Address; to : Address; data : Storage_Array; size : Positive) return Integer;

	procedure attach(self : Protocol; obs : access Observer; addr : Adress);
	procedure detach(self : Protocol; obs : access Observer; addr : Adress);

	function receive(self : Protocol; from : Address; data : Storage_Array; size : Positive) return Integer;

	type Packet is null record; -- @TODO

end relib.protocol;
