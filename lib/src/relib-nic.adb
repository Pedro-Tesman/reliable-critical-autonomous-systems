with Interfaces.C; use Interfaces.C;
with RawSockets;
with relib.ethernet; use relib.ethernet;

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

    -- TODO put this shit unically in another place
    Header_Size : constant := 14;

    procedure init (self : in out NIC; eng : Engine_Access) is
    begin
        self.eng := eng;
        self.eng.open;
        self.addr := self.eng.get_mac;

        for I in self.buffer'Range loop
            self.buffer (I).In_Use := False;
        end loop;

        -- Passing the pointer of the instance to the task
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

    function send (self : in out NIC; dst : in Address; prot : in ProtocolNumber; data : in Storage_Array) return Integer is
        code : Integer;
    begin
        self.eng.send (dst, prot, data, code);
        return code;
    end send;

    function receive (self : in out NIC; src : out Address; prot : out ProtocolNumber; data : out Storage_Array) return Integer is
        code : Integer;
    begin
        self.eng.recv (src, prot, data, code);
        return code;
    end receive;

    function alloc (self : in out NIC; dst : Address; prot : ProtocolNumber; size : Positive) return FrameBuffer_Access is
        Available : constant Natural := self.buffer (self.buffer'First).Data'Length - Header_Size;
        Prot_Val  : constant Natural := Natural (ProtocolNumber'Pos (prot)) mod 65536;
    begin
        if size > Available then
            return null;
        end if;

        for I in self.buffer'Range loop
            if not self.buffer (I).In_Use then
                self.buffer (I).In_Use := True;
                self.buffer (I).Size   := size;
                self.buffer (I).Owner  := 0;

                for J in Storage_Offset (0) .. Storage_Offset (5) loop
                    self.buffer (I).Data (J)     := dst (J);
                    self.buffer (I).Data (6 + J) := self.addr (J);
                end loop;

                self.buffer (I).Data (12) := Storage_Element (Prot_Val / 256);
                self.buffer (I).Data (13) := Storage_Element (Prot_Val mod 256);

                return self.buffer (I)'Unchecked_Access;
            end if;
        end loop;

        return null;
    end alloc;

    function send (self : in out NIC; buf : FrameBuffer_Access) return Integer is
        Dst     : Address;
        Prot    : ProtocolNumber;
        Payload : Storage_Array (0 .. Storage_Offset (buf.Size) - 1);
        Result  : Integer;
    begin
        if buf = null or else not buf.In_Use then
            return -1;
        end if;

        for I in Storage_Offset (0) .. Storage_Offset (5) loop
            Dst (I) := buf.Data (I);
        end loop;

        Prot := ProtocolNumber (Natural (buf.Data (12)) * 256 + Natural (buf.Data (13)));

        for I in Payload'Range loop
            Payload (I) := buf.Data (Storage_Offset (Header_Size) + I);
        end loop;

        self.eng.send (Dst, Prot, Payload, Result);

        --  Records the transmission only if the send was successful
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

    function unmarshal (self : in out NIC; buf : FrameBuffer_Access; src : out Address; dst : out Address; data : out Storage_Array) return Integer is
        pragma Unreferenced (self);
    begin
        if buf = null or else not buf.In_Use then
            return -1;
        end if;

        if data'Length < Storage_Offset (buf.Size - Header_Size) then
            return -1;
        end if;

        for I in Storage_Offset (0) .. Storage_Offset (5) loop
            dst (I) := buf.Data (I);
            src (I) := buf.Data (6 + I);
        end loop;

        for I in 0 .. buf.Size - Header_Size - 1 loop
            data (data'First + Storage_Offset (I)) := buf.Data (Storage_Offset (Header_Size + I));
        end loop;

        return buf.Size - 14;
    end unmarshal;

    function alloc_rx (self : in out NIC; len : Positive; data : Storage_Array) return FrameBuffer_Access is
    begin
        for I in self.buffer'Range loop
            if not self.buffer (I).In_Use then
                self.buffer (I).In_Use := True;
                self.buffer (I).Size   := len;
                self.buffer (I).Owner  := 0;
                for J in 0 .. len - 1 loop
                    self.buffer (I).Data (Storage_Offset (J)) := data (data'First + Storage_Offset (J));
                end loop;
                return self.buffer (I)'Unchecked_Access;
            end if;
        end loop;
        return null;
    end alloc_rx;

    task body Receive_Data_Task is
        Owner : NIC_Access := null;
        MAX_FRAME : constant := 2048;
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
                    data : Storage_Array (0 .. Storage_Offset (MAX_FRAME) - 1);
                    src  : Address;
                    prot : ProtocolNumber;
                    len  : Integer;
                    buf  : FrameBuffer_Access;
                begin
                    Owner.eng.recv (src, prot, data, len);
                    exit when len <= 0;
                    if src /= Owner.addr and data (0) /= Storage_Element (RawSockets.getpid) then
                        buf := Owner.alloc_rx (len, data (0 .. Storage_Offset (len) - 1));
                        if buf /= null then
                            --  registers asynchronous reception before notifying observers.
                            --  equivalent to C++'s On_Rx() in the reception task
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
