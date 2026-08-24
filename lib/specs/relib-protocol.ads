with obslib;
with obslib.observer;
with obslib.observed;
with relib.nic; use relib.nic;
with System.Storage_Elements; use System.Storage_Elements;

package relib.protocol is

	type Port is range 0 .. 65_535;
	for Port'Size use 16;

	PROTO : constant ProtocolNumber := 42;

	-- Poetic liberty to not make things more complex they need to be:
	-- subtype Address is NIC.Address;
	-- At least, for a while

	type Address is record
		Paddr    : relib.nic.Address;
		Port_Num : Port;
	end record;

	No_Address : constant Address := (Paddr => (others => 0), Port_Num => 0);
	Broadcast : constant Address := (Paddr => (others => 16#FF#), Port_Num => 0);

	function Is_Null (A : Address) return Boolean is (A = No_Address);

	package Proto_Obslib is new obslib (D => FrameBuffer_Access, C => Port);
	package Proto_Observer is new Proto_Obslib.Observer;
	package Proto_Observed is new Proto_Obslib.Observed (Observer_Pkg => Proto_Observer);

	subtype Observer        is Proto_Observer.Conditional_Data_Observer;
	subtype Observer_Access is Proto_Observer.Conditional_Data_Observer_Access;

	-- By a while, the message is an arbitrary array of bytes, no need of array
	Header_Size : constant := 0;
	Eth_Header_Size : constant := 14;

	MTU : constant Positive := 50 - Header_Size;

	Max_Observers : constant Positive := 8;

	type Protocol is limited new relib.nic.Observer with private;

	-- Initialization method, we need to subscribe ourself as observing NIC
	procedure Init (Self : in out Protocol; Nic : access relib.nic.NIC);

	-- Destructor method, unsubscribe
	procedure Close (Self : in out Protocol);

	function Send
	  (Self     : in out Protocol;
	   From, To : Address;
	   Payload  : Storage_Array) return Integer;

	function Receive
	  (Self    : in out Protocol;
	   Buf     : FrameBuffer_Access;
	   From    : out Address;
	   Payload : out Storage_Array) return Integer;

	procedure Attach (Obs : Observer_Access; Addr : Address);
	procedure Detach (Obs : Observer_Access; Addr : Address);

private

	overriding procedure Update
	  (Self      : in out Protocol;
	   Condition : in     ProtocolNumber;
	   Data      : in     FrameBuffer_Access);

	type Protocol is limited new relib.nic.Observer with record
		Nic : access relib.nic.NIC;
	end record;

end relib.protocol;
