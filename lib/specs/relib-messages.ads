with relib.ethernet; use relib.ethernet;
with System.Storage_Elements; use System.Storage_Elements;

package relib.messages is
    -- Ports/Address
    type Port is range 0 .. 65_535;
    for Port'Size use 16;

    type Address is record
        Paddr    : PhysicalAddress;
        Port_Num : Port;
    end record;

    type Timestamp is range 0 .. 2**64 - 1;
    for Timestamp'Size use 64;

    -- 0 -> sync; 1 -> Delay req; 2 -> Please sync
    type PtpMessageType is range 0 .. 3;
    for PtpMessageType'Size use 8;

    type ptp_frame is record
        messageType : PtpMessageType;
        echo_ts     : Timestamp;
    end record;

    No_Address : constant Address := (Paddr => (others => 0), Port_Num => 0);
    Broadcast  : constant Address := (Paddr => (others => 16#FF#), Port_Num => 0);

    function Is_Null (A : Address) return Boolean is (A = No_Address);

    type Message is record
        origin : Address;
        data : Storage_Array (0 .. Storage_Offset (MTU - Address'Size));
    end record;

    type Ptp_Message is record
        origin : Address;
        timestamp_1 : Timestamp;
        data : ptp_frame;
    end record;
end relib.messages;
