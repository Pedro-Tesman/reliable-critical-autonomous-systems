package body relib.protocol is

    -- package global, 'flavour' static
    Shared_Observed :
       Proto_Observed.Conditionally_Data_Observed (Max_Observers);

    procedure Init (Self : in out Protocol; use_geo : Boolean) is
    begin
        Self.Nic.Attach (Self'Unchecked_Access, PROTO_INTERNAL);
        Self.Nic.use_geo := use_geo; -- i hate this
        Self.Nic.Init;
    end Init;

    procedure Close (Self : in out Protocol) is
    begin
        Self.Nic.Detach (Self'Unchecked_Access, PROTO_INTERNAL);
        Self.Nic.close;
    end Close;

    function Send
       (Self : in out Protocol; To : Address; Payload : Storage_Array)
        return Integer
    is
        Buf : FrameBuffer_Access;
    begin
        Buf := Self.Nic.alloc (Message'Size);
        if Buf = null then
            return -1;
        end if;

        declare
            Msg : Message;
            for Msg'Address use Buf.Data'Address;
        begin
            Msg.origin := To;
            Msg.data (0 .. Payload'Length - 1) := Payload;
        end;

        declare
            Result : constant Integer := Self.Nic.send (Buf);
        begin
            Self.Nic.free (Buf);
            return Result;
        end;
    end Send;

    function Receive
       (Self      : in out Protocol;
        Buf       : FrameBuffer_Access;
        From      : out Address;
        Timestamp : out relib.messages.Timestamp;
        Pos       : out Position;
        Payload   : out Storage_Array) return Integer
    is
        Local_Buf   : FrameBuffer_Access := Buf;
        Raw         : Storage_Array (0 .. (Message'Size / 8) - 1);
        N           : Integer;
        Payload_Len : Integer;
    begin
        if Local_Buf = null then
            From := No_Address;
            return -1;
        end if;

        N := Self.Nic.unmarshal (Local_Buf, Raw);
        if N < 2 then
            --@TODO
            Self.Nic.free (Local_Buf);
            From := No_Address;
            return -1;
        end if;

        if Payload'Length > Raw'Length then
            Self.Nic.free (Local_Buf);
            return -1;
        end if;

        declare
            Msg : Message;
            for Msg'Address use Buf.Data'Address;
        begin
            From := Msg.origin;
            Timestamp := Msg.ts;
            Pos := Msg.ps;
            Payload := Msg.data (0 .. Payload'Length - 1);
        end;

        Payload_Len := Payload'Length;

        Self.Nic.free (Local_Buf);
        return Payload_Len;
    end Receive;

    -- deixado aqui por compatibilidade entre os testes antigos
    function Receive
       (Self    : in out Protocol;
        Buf     : FrameBuffer_Access;
        From    : out Address;
        Payload : out Storage_Array) return Integer
    is
        ts  : relib.messages.Timestamp;
        pos : relib.messages.Position;
    begin
        return Self.Receive (Buf, From, ts, pos, Payload);
    end Receive;

    procedure Attach (Obs : Observer_Access; Addr : Address) is
    begin
        Shared_Observed.Attach (Obs, Addr.Port_Num);
    end Attach;

    procedure Detach (Obs : Observer_Access; Addr : Address) is
    begin
        Shared_Observed.Detach (Obs, Addr.Port_Num);
    end Detach;

    overriding
    procedure Update
       (Self      : in out Protocol;
        Condition : in ProtocolNumber;
        Data      : in FrameBuffer_Access)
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
            Self.Nic.free (Local_Buf);
        end if;
    end Update;

    function Statistics (Self : in out Protocol) return Statistics_Snapshot is
    begin
        return Self.Nic.Statistics;
    end Statistics;

end relib.protocol;
