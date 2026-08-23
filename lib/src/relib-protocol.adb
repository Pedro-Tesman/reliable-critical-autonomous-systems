with relib.ethernet;

package body relib.protocol is

	--   bytes 14..15 -> Src_Port (2 bytes, big-endian)
	--   bytes 16..17 -> Dst_Port (2 bytes, big-endian)
	--   bytes 18..63 -> payload
	Eth_Header_Size : constant := 14;

	-- package global, 'flavour' static
	Shared_Observed : Poto_Observed.Conditionally_Data_Observed (Max_Observers);

	-- aux functions for dealing with the byte order
	procedure Put_Port_Frame (F : in out relib.ethernet.Frame; At_Offset : Storage_Offset; P : Port) is
		V : constant Natural := Natural (P);
	begin
		F (At_Offset)     := Storage_Element (V / 256);
		F (At_Offset + 1) := Storage_Element (V mod 256);
	end Put_Port_Frame;

	function Get_Port_Frame (F : relib.ethernet.Frame; At_Offset : Storage_Offset) return Port is
	begin
		return Port (Natural (F (At_Offset)) * 256 + Natural (F (At_Offset + 1)));
	end Get_Port_Frame;

	function Get_Port_Raw (Buf : Storage_Array; At_Offset : Storage_Offset) return Port is
	begin
		return Port (Natural (Buf (At_Offset)) * 256 + Natural (Buf (At_Offset + 1)));
	end Get_Port_Raw;
	------------------------------------------------------------------

	procedure Init (Self : in out Protocol; Nic : access relib.nic.NIC) is
	begin
		Self.Nic := Nic;
		Nic.Attach (Self'Unchecked_Access, PROTO);
	end Init;

	procedure Close (Self : in out Protocol) is
	begin
		Self.Nic.Detach (Self'Unchecked_Access, PROTO);
	end Close;

	function Send
	  (Self     : in out Protocol;
	   From, To : Address;
	   Payload  : Storage_Array) return Integer
	is
		Total_Size : constant Positive := Header_Size + Payload'Length;
		Buf        : FrameBuffer_Access;
	begin
		if Payload'Length > MTU then
			return -1; -- Do not fit in MTU'lenght
		end if;

		Buf := Self.Nic.alloc (To.Paddr, PROTO, Total_Size);
		if Buf = null then
			return -1; -- We are over alocation space on nic.buffer...
		end if; -- @TODO enumerate code errors?

		Put_Port_Frame (Buf.Data, Storage_Offset (Eth_Header_Size), From.Port_Num);
		Put_Port_Frame (Buf.Data, Storage_Offset (Eth_Header_Size + 2), To.Port_Num);

		for I in Payload'Range loop
			Buf.Data (Storage_Offset (Eth_Header_Size + Header_Size) + (I - Payload'First))
			  := Payload (I);
		end loop;

		return Self.Nic.send (Buf);
	end Send;

	function Receive
	  (Self    : in out Protocol;
	   Buf     : FrameBuffer_Access;
	   From    : out Address;
	   Payload : out Storage_Array) return Integer
	is
		Local_Buf   : FrameBuffer_Access := Buf;
		Raw         : Storage_Array (0 .. Storage_Offset (MTU + Header_Size - 1)) := (others => 0);
		Src, Dst    : relib.nic.Address;
		N           : Integer;
		Payload_Len : Integer;
	begin
		if Local_Buf = null then
			From := No_Address;
			return -1;
		end if;

		N := Self.Nic.unmarshal (Local_Buf, Src, Dst, Raw);
		if N < Header_Size then
			Self.Nic.free (Local_Buf);
			From := No_Address;
			return -1; -- package is absolutely malformed
		end if;

		From := (Paddr => Src, Port_Num => Get_Port_Raw (Raw, 0));

		Payload_Len := N - Header_Size;
		if Payload'Length < Payload_Len then
			Self.Nic.free (Local_Buf);
			return -1; -- too smal buffer for reading out, so, just free?
		end if;

		for I in 0 .. Payload_Len - 1 loop
			Payload (Payload'First + Storage_Offset (I)) := Raw (Storage_Offset (Header_Size + I));
		end loop;

		Self.Nic.free (Local_Buf);
		return Payload_Len;
	end Receive;

	procedure Attach (Obs : Observer_Access; Addr : Address) is
	begin
		Shared_Observed.Attach (Obs, Addr.Port_Num);
	end Attach;

	procedure Detach (Obs : Observer_Access; Addr : Address) is
	begin
		Shared_Observed.Detach (Obs, Addr.Port_Num);
	end Detach;

	overriding procedure Update
	  (Self      : in out Protocol;
	   Condition : in     ProtocolNumber; -- @TODO implement conditioning
	   Data      : in     FrameBuffer_Access)
	is
		Local_Buf : FrameBuffer_Access := Data;
		Dst_Port  : Port;
	begin
		if Data = null then
			return; -- not today
		end if;

		Dst_Port := Get_Port_Frame (Data.Data, Storage_Offset (Eth_Header_Size + 2));

		if not Shared_Observed.Notify (Dst_Port, Data) then
			-- If and only if there are no interested observer on this package
			-- we can free it right now, it is just garbage for this protocol
			Self.Nic.free (Local_Buf);
		end if;
	end Update;

end relib.protocol;
