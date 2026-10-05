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

    type Msg_Type_Enum is (SYNC, FOLLOW_UP, DELAY_REQ, DELAY_RESP, SYNCPLEASE);
    for Msg_Type_Enum'Size use 8;

    type Msg_Header is record
       MsgType : Msg_Type_Enum;
       Seq_Id  : Natural;
       Src_Id  : Address;
    end record;

    type Sync_Msg is record
       Hdr       : Msg_Header;
       Requester : Address;
       Origin_Ts : Timestamp;
    end record;

    type Follow_Up_Msg is record
       Hdr               : Msg_Header;
       Requester         : Address;
       Precise_Origin_Ts : Timestamp;
    end record;

    type Delay_Req_Msg is record
       Hdr : Msg_Header;
    end record;

    type Delay_Resp_Msg is record
       Hdr        : Msg_Header;
       Requester  : Address;
       Receive_Ts : Timestamp;
    end record;

    type Syncplease_Msg is record
       Hdr : Msg_Header;
    end record;

    No_Address : constant Address := (Paddr => (others => 0), Port_Num => 0);
    Broadcast  : constant Address := (Paddr => (others => 16#FF#), Port_Num => 0);

    function Is_Null (A : Address) return Boolean is (A = No_Address);

    type Message is record
        origin : Address;
        data : Storage_Array (0 .. Storage_Offset (MTU - Address'Size));
    end record;
end relib.messages;
