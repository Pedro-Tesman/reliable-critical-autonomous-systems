with System.Storage_Elements; use System.Storage_Elements;
with relib.messages;

package PTP_Messages is

   type Msg_Type is (SYNC, DELAY_REQ, FOLLOW_UP, DELAY_RESP, SYNCPLEASE);
   for Msg_Type use
     (SYNC       => 16#00#,
      DELAY_REQ  => 16#01#,
      FOLLOW_UP  => 16#08#,
      DELAY_RESP => 16#09#,
      SYNCPLEASE => 16#0E#);
   for Msg_Type'Size use 8;

   type PTP_Timestamp is mod 2 ** 64;
   for PTP_Timestamp'Size use 64;

   type PTP_Header is record
      MsgType : Msg_Type;
      Version : Integer range 0 .. 255 := 2;
      Seq_Id  : Integer range 0 .. 65535;
      Src_Id  : relib.messages.Address;
      Flags   : Integer range 0 .. 255 := 0;
   end record;

   type Syncplease_Msg is record
      Hdr : PTP_Header;
   end record;

   type Sync_Msg is record
      Hdr       : PTP_Header;
      Requester : relib.messages.Address;
      Origin_Ts : PTP_Timestamp;
   end record;

   type Follow_Up_Msg is record
      Hdr               : PTP_Header;
      Requester         : relib.messages.Address;
      Precise_Origin_Ts : PTP_Timestamp;
   end record;

   type Delay_Req_Msg is record
      Hdr : PTP_Header;
   end record;

   type Delay_Resp_Msg is record
      Hdr        : PTP_Header;
      Requester  : relib.messages.Address;
      Receive_Ts : PTP_Timestamp;
   end record;

   -- Helper to extract the message type from a raw Storage_Array
   function Get_Msg_Type (Data : Storage_Array) return Msg_Type;

   -- Unchecked conversions can be used in the FSM to overlay
   -- the Storage_Array received from RELib onto these records.

end PTP_Messages;
