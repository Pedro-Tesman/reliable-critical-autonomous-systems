with RawSockets;              use RawSockets;
with relib.messages;          use relib.messages;
with relib.ethernet;          use relib.ethernet;
with Ada.Unchecked_Conversion;
with System.Storage_Elements; use System.Storage_Elements;
with Ada.Text_IO; use Ada.Text_IO;

package body relib.ptpnode is

    subtype Msg_Buffer is Storage_Array (1 .. 64);

    function Now_Ts (FD : int) return Timestamp is
        Epoch : Timestamp;
        N     : unsigned_short;
    begin
        if FD = -1 then
            return 0;
        end if;
        N := Read (FD, Epoch'Address, 8);

        if N = 8 then
            return Epoch;
        end if;
        return 0;
    end Now_Ts;

    procedure Update_Kernel_Clock
       (Self : in out ptpn; T1, T2 : Timestamp; FD : int)
    is
        pragma Unreferenced (Self);
        val : aliased TSPair;
        N   : unsigned_short;
        pragma Unreferenced (N);
    begin
        if FD /= -1 then
            val.A := unsigned_long (T1);
            val.B := unsigned_long (T2);
            N := write (FD, val'Address, 16);
        end if;
    end Update_Kernel_Clock;

    overriding
    procedure Update
       (Self      : in out ptpn;
        Condition : in relib.ethernet.ProtocolNumber;
        Data      : in NETNIC.FrameBuffer_Access)
    is

        Msg_Arr  : Msg_Buffer;
        Msg_Type : Msg_Type_Enum;
        B        : Integer;
        pragma Unreferenced (B);
    begin
        declare
            Copy_Len : constant Storage_Offset :=
               Storage_Offset'Min (Msg_Arr'Length, Data.Data'Length);
        begin
            Msg_Arr (1 .. Copy_Len) :=
               Data.Data (Data.Data'First .. Data.Data'First + Copy_Len - 1);
        end;

        declare
            Pmsg : PTP_Message;
            for Pmsg'Address use Msg_Arr'Address;
        begin
            Msg_Type := Pmsg.MsgType;

            if Self.Is_Master then
                if Msg_Type = SYNCPLEASE then
                    declare
                        Payload : Storage_Array (0 .. PTP_Message'Size);
                        S_Msg   : PTP_Message;
                        for S_Msg'Address use Payload'Address;
                    begin
                        -- If already syncing, return
                        -- if Self.syncing then return; end if;
                        Self.syncing := True;

                        S_Msg.MsgType := SYNC;
                        S_Msg.ts := Now_Ts (self.FD);

                        -- Put_Line ("[ALPHA 1] <- SYNCPLEASE (from VM" & "?" & ") | => Iniciando rodada, enviando SYNC");
                        B :=
                           Self.nic.send (Broadcast.Paddr, PROTO_PTP, Payload);
                    end;
                elsif Msg_Type = DELAY_REQ then
                    declare
                        Payload : Storage_Array (0 .. PTP_Message'Size);
                        Resp    : PTP_Message;
                        for Resp'Address use Payload'Address;
                    begin
                        Resp.MsgType := DELAY_RESP;
                        Resp.ts := Now_Ts (self.FD);

                        -- Put_Line ("[ALPHA 1] <- DELAY_REQ (from VM" & "?" & ") | => Respondendo DELAY_RESP");
                        B :=
                           Self.nic.send (Broadcast.Paddr, PROTO_PTP, Payload);
                    end;
                end if;
            else
                if Msg_Type = SYNC then
                    declare
                        Payload : Storage_Array (0 .. PTP_Message'Size);
                        Req     : PTP_Message;
                        for Req'Address use Payload'Address;
                    begin
                        if Self.State /= WAIT_SYNC then
                            return;
                        end if;

                        -- Put_Line ("[BETA" & To_Id ((Paddr => Self.nic.addr, Port_Num => 0)) & "] <- SYNC (target VM" & "?" & ") | Action: Enviando DELAY_REQ");

                        Self.T2 := Now_Ts (self.FD);
                        Self.State := WAIT_DELAY_RESP;
                        Self.Time_Since_Last := 0;

                        Self.T1 := Pmsg.ts;
                        Req.MsgType := DELAY_REQ;

                        Update_Kernel_Clock (Self, Self.T1, Self.T2, self.FD);

                        B :=
                           Self.nic.send (Broadcast.Paddr, PROTO_PTP, Payload);
                        Self.T3 := Now_Ts (self.FD);
                    end;
                elsif Msg_Type = DELAY_RESP then
                    declare
                        Diff_Ms_D, Diff_Sm_D : Timestamp_Diff;
                    begin
                        if Self.State /= WAIT_DELAY_RESP then
                            return;
                        end if;

                        Self.T4 := Pmsg.ts;
                        Diff_Ms_D := Self.T2 - Self.T1;
                        Diff_Sm_D := Self.T4 - Self.T3;
                        Self.Mean_Delay := (Diff_Ms_D - Diff_Sm_D) / 2;

                        -- Put_Line ("[BETA" & To_Id ((Paddr => Self.nic.addr, Port_Num => 0)) & "] <- DELAY_RESP | Action: Sincronizando relogio");
                        Update_Kernel_Clock (Self, Self.T3, Self.T4, self.FD);
                        -- Put_Line ("[BETA" & To_Id ((Paddr => Self.nic.addr, Port_Num => 0)) & "] Delay: " & Self.Mean_Delay'Image);

                        Self.State := WAIT_SYNC;
                        Self.Time_Since_Last := 0;
                    end;
                end if;
            end if;
        end;
    end Update;

    procedure Init (Self : aliased in out ptpn; Is_Master : Boolean := False)
    is
    begin
        Self.FD := Open ("/dev/ptp", 2, 2);
        Self.Is_Master := Is_Master;
        Self.nic.init;
        Self.nic.Attach (Self'Unchecked_Access, relib.ethernet.PROTO_PTP);
        if not Is_Master then
            Self.Timer.Start (Self'Address);
        end if;
    end Init;

    function To_ptpn_Access is new
       Ada.Unchecked_Conversion (System.Address, ptpn_Access);

    function Get_Mean_Delay (Self : ptpn) return relib.messages.Timestamp_Diff
    is
    begin
        return Self.Mean_Delay;
    end Get_Mean_Delay;

    function Check_Syncplease (Self : in out ptpn) return Boolean is
        Result : constant Boolean := Self.Syncplease_Fired;
    begin
        Self.Syncplease_Fired := False;
        return Result;
    end Check_Syncplease;

    task body Timer_Task is
        Owner   : ptpn_Access := null;
        Msg     : PTP_Message;
        Payload : Storage_Array (0 .. PTP_Message'Size);
        for Msg'Address use Payload'Address;
        B       : Integer;
        N     : Integer := 0;
        Drift : Timestamp_Diff := 0;
        dt    : Long_Float := 0.0;
        pragma Unreferenced (B);
    begin
        accept Start (Ow : System.Address) do
            Owner := To_ptpn_Access (Ow);
        end Start;

        Msg.MsgType := SYNCPLEASE;
        while N < 3 loop
            B := Owner.nic.send (Broadcast.Paddr, PROTO_PTP, Payload);
            delay 1.0;
            Drift := Drift + Owner.Mean_Delay;
            N := N + 1;
        end loop;
        Drift := (Drift / 3);
        dt := 0.0005 / (Long_Float (Drift) / 100000.0);

        if dt < 0.1 then dt := 0.1; end if;
        if dt > 7.0 then dt := 7.0; end if;

        Put_Line ("Dt: " & dt'Image);
        loop
            Owner.Time_Since_Last := Owner.Time_Since_Last + 100;

            if Owner.State = WAIT_SYNC and then Owner.Time_Since_Last >= 1000
            then
                Msg.MsgType := SYNCPLEASE;
                Owner.Syncplease_Fired := True;

                -- Put_Line ("[BETA" & To_Id ((Paddr => Owner.nic.addr, Port_Num => 0)) & "] => Disparando SYNCPLEASE (to ALPHA)");
                B := Owner.nic.send (Broadcast.Paddr, PROTO_PTP, Payload);
                Owner.Time_Since_Last := 0;
            elsif Owner.State /= WAIT_SYNC
               and then Owner.Time_Since_Last >= 5000
            then
                Owner.State := WAIT_SYNC;
                Owner.Time_Since_Last := 1000;
            end if;
            delay Duration (dt);
        end loop;
    end Timer_Task;
end relib.ptpnode;
