with obslib;
with obslib.observer;
with obslib.observed;
with relib.nic; use relib.nic;
with System.Storage_Elements; use System.Storage_Elements;

package relib.protocol is
    -- Type herritage
    subtype FrameBuffer_Access is NIC.FrameBuffer_Access;

    -- Ports/Address (TODO, and to find a better place to them)
    type Port is range 0 .. 65_535;
    for Port'Size use 16;

    PROTO : constant ProtocolNumber := 16#6767#;

    type Address is record
        Paddr    : relib.nic.Address;
        Port_Num : Port;
    end record;

    No_Address : constant Address := (Paddr => (others => 0), Port_Num => 0);
    Broadcast  : constant Address := (Paddr => (others => 16#FF#), Port_Num => 0);

    function Is_Null (A : Address) return Boolean is (A = No_Address);

    Header_Size     : constant := 2;
    Eth_Header_Size : constant := 14;

    MTU : constant Positive := 50 - Header_Size;

    -- Observing
    package Proto_Obslib is new obslib
      (D         => FrameBuffer_Access,
       C         => Port,
       Free_Data => NIC.Free_Buffer);

    package Proto_Observer is new Proto_Obslib.Observer;
    package Proto_Observed is new Proto_Obslib.Observed (Observer_Pkg => Proto_Observer);

    subtype Observer        is Proto_Observer.Conditional_Data_Observer;
    subtype Observer_Access is Proto_Observer.Conditional_Data_Observer_Access;

    Default_Max_Observers : constant Positive := 8;
    Default_Buffer_Size   : constant Positive := 128;

    Max_Observers : constant Positive := Default_Max_Observers;

    -- Protocol
    type Protocol is limited new relib.nic.Observer with private;

    -- TODO to constructize/destructize
    procedure Init (Self : in out Protocol; Eng : relib.nic.Engine_Access);
    procedure Close (Self : in out Protocol);

    function Send
      (Self     : in out Protocol;
       From, To : Address;
       Payload  : Storage_Array) return Integer;

    function Receive
      (Self    : in out Protocol;
       Buf     : FrameBuffer_Access;
       From    : out Address;
       Payload : out Storage_Array) return Integer;

    procedure Attach (Obs : Observer_Access; Addr : Address);
    procedure Detach (Obs : Observer_Access; Addr : Address);

    subtype Statistics_Type is nic.Statistics_Type;
    subtype Statistics_Snapshot is nic.Statistics_Snapshot;

    function Statistics (Self : in out Protocol) return Statistics_Snapshot;

private

    subtype NIC_Device is relib.nic.NIC
      (Max_Observers => Default_Max_Observers,
       Buffer_Size   => Default_Buffer_Size);

    type NIC_Device_Access is access all NIC_Device;
	overriding procedure Update
      (Self      : in out Protocol;
		 Condition : in     ProtocolNumber;
		 Data      : in     FrameBuffer_Access);

    type Protocol is limited new relib.nic.Observer with record
        Nic : NIC_Device_Access;
    end record;

end relib.protocol;
