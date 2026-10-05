package body relib.communicator is

	procedure Init
      (Self  : in out Communicator;
       Addr  : relib.messages.Address)
    is
	begin
		Self.Addr    := Addr;
		Protocol.Attach (Self'Unchecked_Access, Addr);
		self.Channel.Init;
	end Init;

	procedure Close (Self : in out Communicator) is
    begin
		protocol.Detach (Self'Unchecked_Access, Self.Addr);
        Self.Channel.Close;
    end Close;

	function Send (Self : in out Communicator; Msg : Storage_Array) return Boolean is
		Result : Integer;
		Bcast  : relib.messages.Address := relib.messages.Broadcast;
	begin
		Bcast.Port_Num := Self.Addr.Port_Num;
		Result := Self.Channel.Send (Bcast, Msg);
		return Result > 0;
	end Send;

	function Receive
	  (Self : in out Communicator;
	 Msg  : out Storage_Array;
	 From : out relib.messages.Address) return Boolean
	is
		Buf  : Protocol.FrameBuffer_Access;
		Size : Integer;
	begin
		Buf  := Self.Updated;
		Size := Self.Channel.Receive (Buf, From, Msg);
		return Size > 0;
	end Receive;

	function Statistics (Self : in out Communicator) return Statistics_Snapshot is
	begin
		return Self.Channel.Statistics;
	end Statistics;

end relib.communicator;
