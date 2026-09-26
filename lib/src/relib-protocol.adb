package body relib.protocol is

    -- package global, 'flavour' static
    Shared_Observed : Proto_Observed.Conditionally_Data_Observed (Max_Observers);

    procedure Init (Self : in out Protocol; Eng : relib.nic.Engine_Access) is
    begin
        Self.Nic := new NIC_Device;
        Self.Nic.Attach (Self'Unchecked_Access, 0);
        Self.Nic.Init (Eng);
    end Init;

    procedure Close (Self : in out Protocol) is
    begin
        if Self.Nic /= null then
            Self.Nic.Detach (Self'Unchecked_Access, 0);
            Self.Nic.close;
            Self.Nic := null;
        end if;
    end Close;

    function Send
      (Self     : in out Protocol;
       To : Address;
       Payload  : Storage_Array) return Integer
    is
        Buf        : FrameBuffer_Access;
    begin
        if Self.Nic = null then
            return -1;
        end if;

        Buf := Self.Nic.alloc (To.Paddr, PROTO, Message'Size);
        if Buf = null then
            return -1;
        end if;

        declare
            Msg : Message;
            for Msg'Address use Buf.Data'Address;
        begin
            Msg.origin := Broadcast;
            Msg.data := Payload;
        end;

        declare
            Result : constant Integer := Self.Nic.send (Buf);
        begin
            Self.Nic.free (Buf);
            return Result;
        end;
    end Send;

    function Receive
      (Self    : in out Protocol;
       Buf     : FrameBuffer_Access;
       From    : out Address;
       Payload : out Storage_Array) return Integer
    is
        Local_Buf   : FrameBuffer_Access := Buf;
        Raw         : Storage_Array (0 .. (Message'Size / 8) - 1);
        Src, Dst    : relib.ethernet.PhysicalAddress;
        N           : Integer;
        Payload_Len : Integer;
    begin
        if Self.Nic = null or else Local_Buf = null then
            From := No_Address;
            return -1;
        end if;

        N := Self.Nic.unmarshal (Local_Buf, Src, Dst, Raw);
        if N < 2 then --@TODO
            Self.Nic.free (Local_Buf);
            From := No_Address;
            return -1;
        end if;

        if Payload'Length < Raw'Length then
            Self.Nic.free (Local_Buf);
            return -1;
        end if;

        declare
            Msg : Message;
            for Msg'Address use Buf.Data'Address;
        begin
            From := Msg.origin;
            Payload := Msg.data;
        end;

        Payload_Len := Payload'Length;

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
       Condition : in     ProtocolNumber;
       Data      : in     FrameBuffer_Access)
    is
        Local_Buf : FrameBuffer_Access := Data;
        Dst_Port  : Port;
    begin
        if Data = null then
            return;
        end if;

        declare
            Msg : Message;
            for Msg'Address use Data.Data'Address;
        begin
            Dst_Port := Msg.origin.Port_Num;
        end;

        if not Shared_Observed.Notify (Dst_Port, Data) then
            if Self.Nic /= null then
                Self.Nic.free (Local_Buf);
            end if;
        end if;
    end Update;

    function Statistics (Self : in out Protocol) return Statistics_Snapshot is
    begin
        if Self.Nic = null then
            return (others => 0);
        end if;
        return Self.Nic.Statistics;
    end Statistics;

end relib.protocol;
