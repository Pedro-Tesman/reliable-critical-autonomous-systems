with relib.protocol; use relib.protocol;
--with relib.nic;      use relib.nic;
with relib.message;  use relib.message;
with relib.ethernet;

package relib.communicator is

	-- Ammount of messages until start discarding
	Default_Capacity : constant Positive := 8;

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

	--  Retorna snapshot das estatísticas de rede acumuladas pela NIC.
	--  Exigido pelo PDF (Etapa 1): latência média deve ser computada
	--  automaticamente ao final da sequência executada pelo make.
	function Statistics (Self : in out Communicator) return relib.ethernet.Statistics_Snapshot;

private

	type Protocol_Access is access all relib.protocol.Protocol;

	type Communicator is
	  new relib.protocol.Proto_Observer.Concurrent_Observer (Default_Capacity) with record
		Channel : Protocol_Access;
		Addr    : relib.protocol.Address;
	end record;

end relib.communicator;
