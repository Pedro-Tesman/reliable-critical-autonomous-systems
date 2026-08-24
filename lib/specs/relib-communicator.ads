with relib.protocol; use relib.protocol;
with relib.nic;      use relib.nic;
with relib.message;  use relib.message;

package relib.communicator is

	-- Ammount of messages unitil start discarting
	Default_Capacity : constant Positive := 8;

	type Communicator is
	  new relib.protocol.Proto_Observer.Concurrent_Observer (Default_Capacity) with private;

	procedure Init
	  (Self    : in out Communicator;
	   Channel : access relib.protocol.Protocol;
	   Addr    : relib.protocol.Address);

	procedure Close (Self : in out Communicator);

	function Send (Self : in out Communicator; Msg : relib.message.Message) return Boolean;

	function Receive
	  (Self : in out Communicator;
	   Msg  : out relib.message.Message;
	   From : out relib.protocol.Address) return Boolean;

private

	type Communicator is
	  new relib.protocol.Proto_Observer.Concurrent_Observer (Default_Capacity) with record
		Channel : access relib.protocol.Protocol;
		Addr    : relib.protocol.Address;
	end record;

end relib.communicator;
