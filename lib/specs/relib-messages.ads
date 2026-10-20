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

    type Timestamp_Diff is range -(2**63) .. 2**63 - 1;
    for Timestamp_Diff'Size use 64;

    function "-" (A, B : Timestamp) return Timestamp_Diff;

    type Msg_Type_Enum is (SYNC, DELAY_REQ, DELAY_RESP, SYNCPLEASE);
    for Msg_Type_Enum'Size use 8;

    type PTP_Message is record
        origin : Address;
        ts : Timestamp;
        target : Address;
        MsgType : Msg_Type_Enum;
    end record;

    type axis is range -2**31 .. 2**31 - 1;
    for axis'Size use 32;

    type Position is record
        x : axis;
        y : axis;
    end record;
    for Position'Size use 64;

    No_Address : constant Address := (Paddr => (others => 0), Port_Num => 0);
    Broadcast  : constant Address := (Paddr => (others => 16#FF#), Port_Num => 0);

    function Is_Null (A : Address) return Boolean is (A = No_Address);

    type Message is record
        origin : Address;
        ts : Timestamp;
        ps : Position;
        data : Storage_Array (0 .. Storage_Offset (MTU - Address'Size));
    end record;
end relib.messages;
