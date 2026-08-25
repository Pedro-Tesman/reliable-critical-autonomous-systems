--with System.Storage_Elements; use System.Storage_Elements;
with Interfaces.C; use Interfaces.C; use type Interfaces.C.int;
--with relib.ethernet;

package body relib.nic is
    Header_Size : constant := 14;

    procedure init (self : in out NIC) is
    begin
        self.eng.open;
        self.addr := self.eng.e_mac;

        for I in self.buffer'Range loop
            self.buffer (I).In_Use := False;
        end loop;

        -- Passa o ponteiro da instancia para a task
        self.Rx_Task.Start (self'Unchecked_Access);
    end init;

    function send (self : in out NIC; dst : in Address; prot : in ProtocolNumber; data : in Storage_Array) return Integer is
    begin
        return self.eng.send (dst, prot, data);
    end send;

    function receive (self : in out NIC; src : out Address; prot : out ProtocolNumber; data : out Storage_Array) return Integer is
    begin
        return self.eng.recv (src, prot, data);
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

        Result := self.eng.send (Dst, Prot, Payload);

        --  Registra a transmissão apenas se o envio foi bem-sucedido.
        --  Equivalente a On_Tx() do C++ chamado após cada send().
        if Result > 0 then
            self.Stats.On_Tx (buf.Size);
        end if;

        return Result;
    end send;

--    procedure free (self : in out NIC; buf : in out FrameBuffer_Access) is
    procedure free (buf : in out FrameBuffer_Access) is 
    begin
        if buf /= null then
            buf.In_Use := False;
            buf.Size   := 0;
        end if;
        buf := null;
    end free;

--    function unmarshal (self : in out NIC; buf : FrameBuffer_Access; src : out Address; dst : out Address; data : out Storage_Array) return Integer is
    function unmarshal (buf : FrameBuffer_Access; src : out Address; dst : out Address; data : out Storage_Array) return Integer is
    begin
        if buf = null or else not buf.In_Use then
            return -1;
        end if;

        if data'Length < Storage_Offset (buf.Size) then
            return -1;
        end if;

        for I in Storage_Offset (0) .. Storage_Offset (5) loop
            dst (I) := buf.Data (I);
            src (I) := buf.Data (6 + I);
        end loop;

        for I in 0 .. buf.Size - 1 loop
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
    begin
        accept Start (Ow : NIC_Access) do
            Owner := Ow;
        end Start;

        loop
            if not Owner.eng.wait_for_packet (-1) then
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
                    len := Owner.eng.recv (src, prot, data);
                    exit when len <= 0;

                    buf := Owner.alloc_rx (len, data (0 .. Storage_Offset (len) - 1));
                    if buf /= null then
                        --  Registra recepção assimíncrona antes de notificar observers.
                        --  Equivalente a On_Rx() do C++ na tarefa de recepção.
                        Owner.Stats.On_Rx (len);
                        -- fds := Owner.Notify (prot, buf); -- nada é feito com esse fds
                        if Owner.Notify (prot, buf) then
                            null;
                        end if;
                    end if;
                end;
            end loop;
        end loop;
    end Receive_Data_Task;

    ---------------------------------------------------------------------------
    --  Statistics
    --  Delega ao protected object interno Stats e retorna um snapshot.
    --  Equivalente a `const Statistics & NIC::statistics()` da API do PDF.
    ---------------------------------------------------------------------------
    function Statistics (self : in out NIC) return ethernet.Statistics_Snapshot is
    begin
        return self.Stats.Get_Snapshot;
    end Statistics;

end relib.nic;
