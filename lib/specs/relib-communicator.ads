with relib.messages;
with relib.protocol; use relib.protocol;
with relib.nic;
with System.Storage_Elements; use System.Storage_Elements;

package relib.communicator is

    -- Comunicator
	Default_Capacity : constant Positive := 32;	-- Ammount of messages until start discarding

	type Communicator is
      new relib.protocol.Proto_Observer.Concurrent_Observer (Default_Capacity)
    with private;

	procedure Init
      (Self  : in out Communicator;
       Addr  : relib.messages.Address;
       Eng   : relib.nic.Engine_Access);

	procedure Close (Self : in out Communicator);

    function Send (Self : in out Communicator;
                   Msg : in Storage_Array) return Boolean;

	function Receive
	  (Self : in out Communicator;
	 Msg  : out Storage_Array;
	 From : out relib.messages.Address) return Boolean;

    -- type herritage
    subtype Statistics_Type is relib.protocol.Statistics_Type;
    subtype Statistics_Snapshot is relib.protocol.Statistics_Snapshot;

   --  returns net stats snapshots collected by the NIC
   --  average latency must be computed automatically at the end of the sequence
	function Statistics (Self : in out Communicator) return relib.protocol.Statistics_Snapshot;

private

	type Protocol_Access is access all relib.protocol.Protocol;

	type Communicator is
	  new relib.protocol.Proto_Observer.Concurrent_Observer (Default_Capacity) with record
		Channel : Protocol_Access;
		Addr    : relib.messages.Address;
	end record;

end relib.communicator;
