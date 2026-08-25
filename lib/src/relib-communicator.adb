with Ada.Unchecked_Deallocation;
with relib.ethernet; use relib.ethernet;

package body relib.communicator is

	procedure Free_Protocol is new Ada.Unchecked_Deallocation
      (Object => relib.protocol.Protocol,
		 Name   => Protocol_Access);

	procedure Init
      (Self : in out Communicator;
		 Addr : relib.protocol.Address)
    is
	begin
		Self.Channel := new relib.protocol.Protocol;
		Self.Channel.Init;
		Self.Addr    := Addr;
		relib.protocol.Attach (Self'Unchecked_Access, Addr);
	end Init;

	procedure Close (Self : in out Communicator) is
    begin
		relib.protocol.Detach (Self'Unchecked_Access, Self.Addr);
		if Self.Channel /= null then
			Free_Protocol (Self.Channel);
		end if;
	end Close;

	function Send (Self : in out Communicator; Msg : relib.message.Message) return Boolean is
		Result : Integer;
	begin
		if Self.Channel = null then
			return False;
		end if;

		Result := Self.Channel.Send (Self.Addr, relib.protocol.Broadcast, Msg.Data);
		return Result > 0;
	end Send;

	function Receive
	  (Self : in out Communicator;
	 Msg  : out relib.message.Message;
	 From : out relib.protocol.Address) return Boolean
	is
		Buf  : FrameBuffer_Access;
		Size : Integer;
	begin
		if Self.Channel = null then
            return False;
		end if;

		Buf  := Self.Updated;
		Size := Self.Channel.Receive (Buf, From, Msg.Data);
		return Size > 0;
	end Receive;

	---------------------------------------------------------------------------
	--  Statistics
	--  Delega pela cadeia Communicator -> Protocol -> NIC -> Stats.Get_Snapshot.
	---------------------------------------------------------------------------
	function Statistics (Self : in out Communicator) return relib.ethernet.Statistics_Snapshot is
	begin
		if Self.Channel = null then
			return (others => 0);
		end if;
		return Self.Channel.Statistics;
	end Statistics;

end relib.communicator;
