with obslib;
with obslib.observer;
with obslib.observed;
with relib.Nic;
with relib.messages;          use relib.messages;
with System.Storage_Elements; use System.Storage_Elements;
with relib.ethernet;          use relib.ethernet;

generic
    with package nic is new relib.nic (<>);
    use nic;
package relib.protocol is
    -- Type herritage
    subtype FrameBuffer_Access is NIC.FrameBuffer_Access;

    -- Observing
    package Proto_Obslib is new
       obslib
          (D         => FrameBuffer_Access,
           C         => Port,
           Free_Data => NIC.Free_Buffer);

    package Proto_Observer is new Proto_Obslib.Observer;
    package Proto_Observed is new
       Proto_Obslib.Observed (Observer_Pkg => Proto_Observer);

    subtype Observer is Proto_Observer.Conditional_Data_Observer;
    subtype Observer_Access is Proto_Observer.Conditional_Data_Observer_Access;

    Default_Max_Observers : constant Positive := 8;
    Default_Buffer_Size   : constant Positive := 128;

    Max_Observers : constant Positive := Default_Max_Observers;

    -- Protocol
    type Protocol is limited new nic.Observer with private;

    -- TODO to constructize/destructize
    procedure Init (Self : in out Protocol; use_geo : Boolean);
    procedure Close (Self : in out Protocol);

    function Send
       (Self : in out Protocol; To : Address; Payload : Storage_Array)
        return Integer;

    function Receive
       (Self      : in out Protocol;
        Buf       : FrameBuffer_Access;
        From      : out Address;
        Timestamp : out relib.messages.Timestamp;
        Pos       : out Position;
        Payload   : out Storage_Array) return Integer;

    -- deixado aqui por causa de compatibilidade com os testes antigos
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

    subtype NIC_Device is
       nic.NIC
          (Max_Observers => Default_Max_Observers,
           Buffer_Size => Default_Buffer_Size);

    type NIC_Device_Access is access all NIC_Device;
    overriding
    procedure Update
       (Self      : in out Protocol;
        Condition : in ProtocolNumber;
        Data      : in FrameBuffer_Access);

    type Protocol is limited new nic.Observer with record
        Nic : NIC_Device;
    end record;

end relib.protocol;
