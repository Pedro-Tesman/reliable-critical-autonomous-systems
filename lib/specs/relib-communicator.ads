with relib.protocol; use relib.protocol;
with relib.message;  use relib.message;
with relib.ethernet;

package relib.communicator is

	-- Ammount of messages until start discarding
	Default_Capacity : constant Positive := 32;

	type Communicator is
	  new relib.protocol.Proto_Observer.Concurrent_Observer (Default_Capacity) with private;

	procedure Init
	  (Self : in out Communicator;
	 Addr : relib.protocol.Address);

	procedure Close (Self : in out Communicator);

	function Send (Self : in out Communicator; Msg : relib.message.Message) return Boolean;

	function Receive
	  (Self : in out Communicator;
	 Msg  : out relib.message.Message;
	 From : out relib.protocol.Address) return Boolean;

   --  returns net stats snapshots collected by the NIC
   --  average latency must be computed automatically at the end of the sequence
	function Statistics (Self : in out Communicator) return relib.ethernet.Statistics_Snapshot;

private

	type Protocol_Access is access all relib.protocol.Protocol;

	type Communicator is
	  new relib.protocol.Proto_Observer.Concurrent_Observer (Default_Capacity) with record
		Channel : Protocol_Access;
		Addr    : relib.protocol.Address;
	end record;

end relib.communicator;
