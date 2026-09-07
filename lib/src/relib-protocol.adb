--with relib.ethernet;
with Ada.Unchecked_Deallocation;

package body relib.protocol is

    -- package global, 'flavour' static
    Shared_Observed : Proto_Observed.Conditionally_Data_Observed (Max_Observers);

    procedure Free_NIC is new Ada.Unchecked_Deallocation
      (Object => NIC_Device,
       Name   => NIC_Device_Access);

    procedure Init (Self : in out Protocol; Drain : Boolean := True) is
    begin
        -- 1. Allocates its own NIC using the constrained subtype
        Self.Nic := new NIC_Device;

        -- 2. Initializes the raw hardware/socket of the NIC
        Self.Nic.Init;

        -- 3. Set socket drainage mode BEFORE the Rx task starts processing
        Self.Nic.Drain_Socket := Drain;

        -- 4. Registers the protocol itself as an Observer of the NIC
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

        N := Self.Nic.unmarshal (Local_Buf, Src, Dst, Raw);
        if N < Header_Size then
            Self.Nic.free (Local_Buf);
            From := No_Address;
            return -1;
        end if;

        From := (Paddr => Src, Port_Num => 0); -- Get_Port_Raw (Raw, 0));

        Payload_Len := N - Header_Size;
        if Payload'Length < Storage_Offset (Payload_Len) then
            Self.Nic.free (Local_Buf);
            return -1;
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
