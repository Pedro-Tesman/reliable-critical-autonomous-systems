--with relib.ethernet;
with Ada.Unchecked_Deallocation;

package body relib.protocol is

    -- package global, 'flavour' static
    Shared_Observed : Proto_Observed.Conditionally_Data_Observed (Max_Observers);

procedure Free_NIC is new Ada.Unchecked_Deallocation
      (Object => NIC_Device,
       Name   => NIC_Device_Access);

    -- aux functions for dealing with the byte order
    -- comentado pois nao é usado em nenhum lugar
--    procedure Put_Port_Frame (F : in out relib.ethernet.Frame; At_Offset : Storage_Offset; P : Port) is
--        V : constant Natural := Natural (P);
--    begin
--        F (At_Offset)     := Storage_Element (V / 256);
--        F (At_Offset + 1) := Storage_Element (V mod 256);
--    end Put_Port_Frame;

    -- comentado pois não é usado em nenhum lugar
--    function Get_Port_Frame (F : relib.ethernet.Frame; At_Offset : Storage_Offset) return Port is
--    begin
--        return Port (Natural (F (At_Offset)) * 256 + Natural (F (At_Offset + 1)));
--    end Get_Port_Frame;

    -- comentado pois não é usado em nenhum lugar
--    function Get_Port_Raw (Buf : Storage_Array; At_Offset : Storage_Offset) return Port is
--    begin
--        return Port (Natural (Buf (At_Offset)) * 256 + Natural (Buf (At_Offset + 1)));
--    end Get_Port_Raw;

    ------------------------------------------------------------------

    procedure Init (Self : in out Protocol) is
    begin
        -- 1. Aloca a propria NIC com seus discriminantes
        Self.Nic := new relib.nic.NIC (Max_Observers => 8, Buffer_Size => 16);

        -- 2. Inicializa o hardware/socket cru da NIC
        Self.Nic.Init;

        -- 3. Registra o proprio protocolo como Observer da NIC
        Self.Nic.Attach (Self'Unchecked_Access, PROTO);
    end Init;

    procedure Close (Self : in out Protocol) is
    begin
        if Self.Nic /= null then
            Self.Nic.Detach (Self'Unchecked_Access, PROTO);
            Free_NIC (Self.Nic);
        end if;
    end Close;

    function Send
      (Self     : in out Protocol;
       From, To : Address;
       Payload  : Storage_Array) return Integer
    is
        Total_Size : constant Positive := Header_Size + Payload'Length;
        Buf        : FrameBuffer_Access;
    begin
        if Self.Nic = null or else Payload'Length > MTU then
            return -1;
        end if;

        Buf := Self.Nic.alloc (To.Paddr, PROTO, Total_Size);
        if Buf = null then
            return -1;
        end if;

        for I in Payload'Range loop
            Buf.Data (Storage_Offset (Eth_Header_Size + Header_Size) + (I - Payload'First)) := Payload (I);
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
        if Self.Nic = null or else Local_Buf = null then
            From := No_Address;
            return -1;
        end if;

        N := relib.nic.unmarshal (Local_Buf, Src, Dst, Raw);
        if N < Header_Size then
            relib.nic.free (Local_Buf);
            From := No_Address;
            return -1;
        end if;

        From := (Paddr => Src, Port_Num => 0); -- Get_Port_Raw (Raw, 0));

        Payload_Len := N - Header_Size;
        if Payload'Length < Storage_Offset (Payload_Len) then
            relib.nic.free (Local_Buf);
            return -1;
        end if;

        for I in 0 .. Payload_Len - 1 loop
            Payload (Payload'First + Storage_Offset (I)) := Raw (Storage_Offset (Header_Size + I));
        end loop;

        relib.nic.free (Local_Buf);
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

        Dst_Port := 0; -- Get_Port_Frame (Data.Data, Storage_Offset (Eth_Header_Size + 2));

        if not Shared_Observed.Notify (Dst_Port, Data) then
            if Self.Nic /= null then
                relib.nic.free (Local_Buf);
            end if;
        end if;
    end Update;

    ---------------------------------------------------------------------------
    --  Statistics
    --  Delega à NIC subjacente; retorna um snapshot atômico e consistente.
    ---------------------------------------------------------------------------
    function Statistics (Self : in out Protocol) return relib.ethernet.Statistics_Snapshot is
    begin
        if Self.Nic = null then
            return (others => 0);
        end if;
        return Self.Nic.Statistics;
    end Statistics;

end relib.protocol;
