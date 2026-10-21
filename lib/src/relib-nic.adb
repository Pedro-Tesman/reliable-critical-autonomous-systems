with Interfaces.C; use Interfaces.C;
with RawSockets;
with relib.messages;

package body relib.nic is
    package body stats is
        protected body Statistics is

            procedure On_Tx (Bytes : in Natural) is
            begin
                Tx_Packets := Tx_Packets + 1;
                Tx_Bytes   := Tx_Bytes + Unsigned_64 (Bytes);
            end On_Tx;

            procedure On_Rx (Bytes : in Natural) is
            begin
                Rx_Packets := Rx_Packets + 1;
                Rx_Bytes   := Rx_Bytes + Unsigned_64 (Bytes);
            end On_Rx;

            function Get_Snapshot return Statistics_Snapshot is
            begin
                return (Tx_Packets => Tx_Packets,
                    Tx_Bytes   => Tx_Bytes,
                    Rx_Packets => Rx_Packets,
                    Rx_Bytes   => Rx_Bytes);
            end Get_Snapshot;

        end Statistics;
    end stats;

    procedure init (self : in out NIC) is
        Path_ptp  : constant char_array := To_C ("/dev/ptp");
        Path_gps  : constant char_array := To_C ("/dev/gps");
    begin
        self.eng.open;
        self.addr := self.eng.get_mac;

        for I in self.buffer'Range loop
            self.buffer (I).In_Use := False;
        end loop;

        self.tfd := RawSockets.Open (Path_ptp, 2, 2);
        self.sfd := RawSockets.Open (Path_gps, 2, 2);

        self.Rx_Task.Start (self'Unchecked_Access);
    end init;

    procedure close (self : in out NIC) is
    begin
        self.eng.stop;
    end close;

    procedure Free_Buffer (B : in out FrameBuffer_Access) is
    begin
        if B /= null then
            B.In_Use := False;
            B.Size   := 0;
            B        := null;
        end if;
    end Free_Buffer;

    function send (self : in out NIC; dst : in PhysicalAddress; prot : in ProtocolNumber; data : in Storage_Array) return Integer is
        code : Integer;
    begin
        self.eng.send (dst, prot, data, code);
        return code;
    end send;

    function receive (self : in out NIC; src : out PhysicalAddress; prot : out ProtocolNumber; data : out Storage_Array) return Integer is
        code : Integer;
    begin
        self.eng.recv (src, prot, data, code);
        return code;
    end receive;

    function alloc (self : in out NIC; len : Integer) return FrameBuffer_Access is
    begin
        for I in self.buffer'Range loop
            if not self.buffer (I).In_Use then
                self.buffer (I).In_Use := True;
                self.buffer (I).Size   := len;

                return self.buffer (I)'Unchecked_Access;
            end if;
        end loop;

        return null;
    end alloc;

    function send (self : in out NIC; buf : FrameBuffer_Access) return Integer is
        Dst     : PhysicalAddress;
        Prot    : ProtocolNumber;
        Result  : Integer;
    begin
        if buf = null or else not buf.In_Use then
            return -1;
        end if;

        Dst  := relib.messages.Broadcast.Paddr;
        Prot := relib.ethernet.PROTO_INTERNAL;

        declare
            Msg : relib.messages.Message;
            for Msg'Address use Buf.Data'Address;
            Result : unsigned_short;
            pragma Unreferenced (Result);
        begin
            Result := RawSockets.read (self.tfd, Msg.ts'Address, 8);
            Result := RawSockets.read (self.sfd, Msg.ps'Address, 8);
        end;

        self.eng.send (Dst, Prot, Buf.Data, Result);

        if Result > 0 then
            self.Stats.On_Tx (buf.Size);
        end if;

        return Result;
    end send;

    procedure free (self : in out NIC; buf : in out FrameBuffer_Access) is
        pragma Unreferenced (self);
    begin
        Free_Buffer (buf);
    end free;

    function unmarshal (self : in out NIC; buf : FrameBuffer_Access; data : out Storage_Array) return Integer is
        pragma Unreferenced (self);
        Copy_Len : Storage_Offset;
    begin
        if buf = null or else not buf.In_Use then
            return -1;
        end if;

        Copy_Len := Storage_Offset'Min (data'Length, buf.Data'Length);
        data (data'First .. data'First + Copy_Len - 1) :=
            buf.Data (buf.Data'First .. buf.Data'First + Copy_Len - 1);

        return buf.Size;
    end unmarshal;

    task body Receive_Data_Task is
        Owner : NIC_Access := null;
        isUp : Boolean;
    begin
        accept Start (Ow : NIC_Access) do
            Owner := Ow;
        end Start;
        loop
            Owner.eng.wait_for_packet (-1, isUp);
            if not isUp then
                exit;
            end if;

            loop
                declare
                    data : Frame;
                    src  : PhysicalAddress;
                    prot : ProtocolNumber;
                    len  : Integer;
                    buf  : FrameBuffer_Access;

                    pos : relib.messages.Position;

                    Msg : relib.messages.Message;
                    for Msg'Address use data'Address;

                    Ok  : unsigned_short;
                    pragma Unreferenced (Ok);
                begin
                    Owner.eng.recv (src, prot, data, len);
                    exit when len <= 0;

                    buf := Owner.alloc (data'Length);
                    if buf /= null then
                        buf.Data := data;

                        -- coordenada da VM atual = (pos.x, pos.y)
                        -- coordenada do remetente = (Msg.ps.x, Msg.ps.y)
                        Ok := RawSockets.read (Owner.sfd, pos'Address, 8);

                        if Owner.use_geo then
                            if (Long_Integer (pos.x) * Long_Integer (Msg.ps.x) > 0 and Long_Integer (pos.y) * Long_Integer (Msg.ps.y) > 0)
                            then
                                Owner.Stats.On_Rx (len);
                                if Owner.Notify (prot, buf) then
                                    null;
                                end if;
                            end if;
                        else
                            Owner.Stats.On_Rx (len);
                            if Owner.Notify (prot, buf) then
                                null;
                            end if;
                        end if;

                    end if;
                end;
            end loop;
        end loop;
    end Receive_Data_Task;

    function Statistics (self : in out NIC) return Statistics_Snapshot is
    begin
        return self.Stats.Get_Snapshot;
    end Statistics;

end relib.nic;
