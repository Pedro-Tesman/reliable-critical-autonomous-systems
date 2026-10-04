with RawSockets; use RawSockets;
with Ada.Text_IO; use Ada.Text_IO;
with relib.messages;

package body relib.ptpnode is
    overriding procedure Update
      (Self      : in out ptpn;
       Condition : in     relib.ethernet.ProtocolNumber;
       Data      : in     NETNIC.FrameBuffer_Access) is
        tsa : Timestamp;
        tsb : Timestamp;
        ret : relib.messages.Ptp_Message;
    begin
        N := Read (FD, tsa'Address, 8);

        if Self.syncing then
            declare
                msg : relib.messages.Ptp_Message;
                for msg'Address use Data.Data;
            begin
                null;
                -- if msg.data.messageType = 1 then
                --    tsb := msg.timestamp_1;

                --    self.nic.alloc (relib.messages.Ptp_Message'Size);
                --    self.nic.send (messages.Broadcast, ethernet.PROTO_PTP, ret);
                -- end if;
            end;
        end if;

    end Update;

    procedure Init (Self : in out ptpn) is
    begin
        Self.Nic.Attach (Self'Unchecked_Access, relib.ethernet.PROTO_PTP);
        Self.Nic.Init;
    end Init;

    procedure Main_Loop is
        FD    : int;
        Path  : constant char_array := To_C ("/dev/ptp");
        Epoch : aliased unsigned_long := 0;
        N     : unsigned_short;
        val   : aliased TSPair;
    begin
        FD := Open (Path, 2, 2);
        if FD = -1  then
            raise Program_Error with "deu ruim /dev/ptp";
        end if;

        loop
            val.A := 200000;
            val.B := 500000;

            N := Read (FD, Epoch'Address, 8);
            Put_Line (N'Image);
            Put_Line (Epoch'Image);
            delay 1.0;

            val.A := 200000;
            val.B := 400000;
            N := write (FD, val'Address, 16);
            Put_Line (N'Image);
            delay 1.0;

        end loop;
    end Main_Loop;
end relib.ptpnode;
