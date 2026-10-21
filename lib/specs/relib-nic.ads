with Interfaces.C;
with relib.engine;
with System;
with obslib;
with obslib.observed;
with obslib.observer;
with System.Storage_Elements; use System.Storage_Elements;
with Interfaces; use Interfaces;
with relib.ethernet; use relib.ethernet;

generic
    type Engine is new relib.engine.Engine with private;
package relib.nic is
    -- Statistics
    package stats is
        type Statistics_Snapshot is record
            Tx_Packets : Unsigned_64 := 0;
            Tx_Bytes   : Unsigned_64 := 0;
            Rx_Packets : Unsigned_64 := 0;
            Rx_Bytes   : Unsigned_64 := 0;
        end record;

        protected type Statistics is
            --  Records a transmission event with 'Bytes' bytes sent.
            procedure On_Tx (Bytes : in Natural);

            --  Records a reception event with 'Bytes' bytes received.
            procedure On_Rx (Bytes : in Natural);

            --  Returns an atomic and consistent copy of all the counters.
            function Get_Snapshot return Statistics_Snapshot;
        private
            Tx_Packets : Unsigned_64 := 0;
            Tx_Bytes   : Unsigned_64 := 0;
            Rx_Packets : Unsigned_64 := 0;
            Rx_Bytes   : Unsigned_64 := 0;
        end Statistics;
    end stats;

    subtype Statistics_Type is relib.nic.stats.Statistics;
    subtype Statistics_Snapshot is relib.nic.stats.Statistics_Snapshot;

    -- FrameBuffers
    subtype Frame is Storage_Array (0 .. Storage_Offset (MTU) - 1);

    type FrameBuffer is record
        Data   : Frame;
        In_Use : Boolean := False;
        Size   : Natural := 0;
        src    : PhysicalAddress;
        dst    : PhysicalAddress;
        prot   : ProtocolNumber;
    end record;

    type FrameBuffer_Pool is array (Positive range <>) of aliased FrameBuffer;
    type FrameBuffer_Access is access all FrameBuffer;

    procedure Free_Buffer (B : in out FrameBuffer_Access);

    -- Observation
    package NIC_Obslib is new obslib
      (D         => FrameBuffer_Access,
       C         => ProtocolNumber,
       Free_Data => Free_Buffer);

    package NIC_Observer is new NIC_Obslib.Observer;
    package NIC_Observed is new NIC_Obslib.Observed (Observer_Pkg => NIC_Observer);

    subtype Observer is NIC_Observer.Conditional_Data_Observer;
    subtype Observer_Access is NIC_Observer.Conditional_Data_Observer_Access;
    subtype Observed is NIC_Observed.Conditionally_Data_Observed;

    -- NIC
    type Engine_Access is access all relib.engine.Engine'Class;

    type NIC;
    type NIC_Access is access all NIC;

    task type Receive_Data_Task is
       entry Start (Ow : NIC_Access);
    end Receive_Data_Task;

    type NIC (Max_Observers : Positive; Buffer_Size : Positive) is
    limited new NIC_Observed.Conditionally_Data_Observed (Max_Observers) with record
        addr         : PhysicalAddress;
        buffer       : aliased FrameBuffer_Pool (1 .. Buffer_Size);
        eng          : Engine;
        Rx_Task      : Receive_Data_Task;
        Stats        : relib.nic.stats.Statistics;
        tfd          : Interfaces.C.int;
        sfd          : Interfaces.C.Int;
        use_geo      : Boolean := False;
    end record;

    procedure init (self : in out NIC);
    procedure close (self : in out NIC);

    function send (self : in out NIC; dst : in PhysicalAddress; prot : in ProtocolNumber; data : in Storage_Array) return Integer;
    function receive (self : in out NIC; src : out PhysicalAddress; prot : out ProtocolNumber; data : out Storage_Array) return Integer;

    function alloc (self : in out NIC; len : Integer) return FrameBuffer_Access;
    function send (self : in out NIC; buf : FrameBuffer_Access) return Integer;
    procedure free (self : in out NIC; buf : in out FrameBuffer_Access);
    function unmarshal (self : in out NIC; buf : FrameBuffer_Access; data : out Storage_Array) return Integer;

    function Statistics (self : in out NIC) return Statistics_Snapshot;

end relib.nic;
