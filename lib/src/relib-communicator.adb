package body relib.communicator is

	procedure Init
	  (Self    : in out Communicator;
	   Channel : access relib.protocol.Protocol;
	   Addr    : relib.protocol.Address)
	is
	begin
		Self.Channel := Channel;
		Self.Addr    := Addr;
		relib.protocol.Attach (Self'Unchecked_Access, Addr);
	end Init;

	procedure Close (Self : in out Communicator) is
	begin
		relib.protocol.Detach (Self'Unchecked_Access, Self.Addr);
	end Close;

	function Send (Self : in out Communicator; Msg : relib.message.Message) return Boolean is
		Result : Integer;
	begin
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
		Buf := Self.Updated;

		Size := Self.Channel.Receive (Buf, From, Msg.Data);
		return Size > 0;
	end Receive;

end relib.communicator;
