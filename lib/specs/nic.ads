with System.Storage_Elements; use System.Storage_Elements;
with obslib.observer; use obslib.observer;
with relib.ethernet;

generic
	type Engine is private;
package relib.nic is
	type NIC is new ConditionalDataObserved with record
	begin
	 	subtype Observer is Conditional_Data_Observer;
	 	subtype Observed is Conditionally_Data_Observed;

		BUFFER_SIZE : Positive;

		subtype Address is ethernet.Address;
		subtype ProtocolNumber is ethernet.Protocol;

		-- Statistics?
		-- ethernet.frame;
	end record;

	function send(dst : Address, prot : ProtocolNumber, data : Storage_array(Range of Positive<>), size : Positive) returns Integer;
	function receive(src : Address, prot : ProtocolNumber, data : Storage_array(Range of Positive<>), size : Positive) returns Integer;

end relib.nic;
