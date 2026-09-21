package body relib.communicator is

	procedure Init
      (Self  : in out Communicator;
       Addr  : relib.protocol.Address;
       Eng   : relib.nic.Engine_Access)
    is
	begin
		--  same reasoning as in Protocol.Init: the communicator is registered
		--  before the channel opens, so no frame arrives at an empty observer
		--  table and gets dropped.
		Self.Addr    := Addr;
		relib.protocol.Attach (Self'Unchecked_Access, Addr);
		Self.Channel := new relib.protocol.Protocol;
		Self.Channel.Init (Eng);
	end Init;

	procedure Close (Self : in out Communicator) is
    begin
		relib.protocol.Detach (Self'Unchecked_Access, Self.Addr);
		if Self.Channel /= null then
			--  Closing the channel is what stops the engine and, through it, the
			--  NIC reception task.  Without this the task stays blocked in
			--  epoll_wait forever and the program never terminates.
			Self.Channel.Close;
			--  Deliberately not freed: the reception task can still be inside a
			--  Notify/Update on this Protocol, and freeing it here would be a
			--  use after free.  The storage goes away with the process.
			Self.Channel := null;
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
		Buf  : Protocol.FrameBuffer_Access;
		Size : Integer;
	begin
		if Self.Channel = null then
            return False;
		end if;

		Buf  := Self.Updated;
		Size := Self.Channel.Receive (Buf, From, Msg.Data);
		return Size > 0;
	end Receive;

	function Statistics (Self : in out Communicator) return Statistics_Snapshot is
	begin
		if Self.Channel = null then
			return (others => 0);
		end if;
		return Self.Channel.Statistics;
	end Statistics;

end relib.communicator;
