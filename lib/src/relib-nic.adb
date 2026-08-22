with obslib.observed; use obslib.observed;
with System.Storage_Elements; use System.Storage_Elements;
with obslib.observer; use obslib.observer;
with relib.ethernet;

package body relib.nic is
	procedure init(self : NIC) is
	begin
		self.eng.open;
	end init;

	function send(self : NIC; dst : Address; prot : ProtocolNumber; data : Storage_array; size : Positive) return Integer is
	begin
		null;
	end send;
	function receive(self : NIC; src : Address; prot : ProtocolNumber; data : Storage_Array; size : Positive) return Integer is
	begin
		null;
	end receive;

	function alloc (self : NIC; dst : Address; prot : ProtocolNumber; size : Positive) return access FrameBuffer;
	function send (self : NIC; buf : access FrameBuffer) return Integer;
	procedure free (self : NIC; buf : access FrameBuffer);
	--function unmarshal (self : NIC; buf : access FrameBuffer; src : Address; dst : Address; data : Storage_Array; size : Positive) return Integer;

	--procedure attach(self : NIC; obs : access Observer; prot : ProtocolNumber);
	--procedure detach(self : NIC; obs : access Observer; prot : ProtocolNumber);
end relib.nic;
