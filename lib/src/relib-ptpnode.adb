with RawSockets; use RawSockets;
with Ada.Text_IO; use Ada.Text_IO;
with relib.messages; use relib.messages;
with relib.ethernet; use relib.ethernet;
with Ada.Unchecked_Conversion;
with System.Storage_Elements; use System.Storage_Elements;

package body relib.ptpnode is

    subtype Msg_Buffer is Storage_Array (1 .. 64);
    
    pragma Warnings (Off, "*types for unchecked conversion*");
    function Sync_To_Array is new Ada.Unchecked_Conversion (Sync_Msg, Msg_Buffer);
    function Follow_To_Array is new Ada.Unchecked_Conversion (Follow_Up_Msg, Msg_Buffer);
    function DReq_To_Array is new Ada.Unchecked_Conversion (Delay_Req_Msg, Msg_Buffer);
    function DResp_To_Array is new Ada.Unchecked_Conversion (Delay_Resp_Msg, Msg_Buffer);
    function Sp_To_Array is new Ada.Unchecked_Conversion (Syncplease_Msg, Msg_Buffer);
    
    function Array_To_Sync is new Ada.Unchecked_Conversion (Msg_Buffer, Sync_Msg);
    function Array_To_FUp is new Ada.Unchecked_Conversion (Msg_Buffer, Follow_Up_Msg);
    function Array_To_DReq is new Ada.Unchecked_Conversion (Msg_Buffer, Delay_Req_Msg);
    function Array_To_DResp is new Ada.Unchecked_Conversion (Msg_Buffer, Delay_Resp_Msg);
    function Array_To_Sp is new Ada.Unchecked_Conversion (Msg_Buffer, Syncplease_Msg);
    pragma Warnings (On, "*types for unchecked conversion*");

    function To_Id (A : relib.messages.Address) return String is
    begin
        return Integer'Image (Integer (A.Paddr (5)));
    end To_Id;

    function Now_Ts return Timestamp is
    begin
        return 123456789; -- mock
    end Now_Ts;

    procedure Update_Kernel_Clock (Self : in out ptpn; T1, T2, T3, T4 : Timestamp; FD : int) is
        pragma Unreferenced (Self, T3, T4);
        val : aliased TSPair;
        N   : unsigned_short;
        pragma Unreferenced (N);
    begin
        if FD /= -1 then
            val.A := unsigned_long (T1);
            val.B := unsigned_long (T2);
            N := write (FD, val'Address, 16);
        end if;
        Put_Line ("[CLOCK] Offset sincronizado via driver.");
    end Update_Kernel_Clock;

    overriding procedure Update
      (Self      : in out ptpn;
       Condition : in     relib.ethernet.ProtocolNumber;
       Data      : in     NETNIC.FrameBuffer_Access) is
        
        Msg_Arr : Msg_Buffer;
        Msg_Type : Msg_Type_Enum;
        B : Integer;
        pragma Unreferenced (B);
    begin
        declare
            Copy_Len : constant Storage_Offset := Storage_Offset'Min (Msg_Arr'Length, Data.Data'Length);
        begin
            Msg_Arr (1 .. Copy_Len) := Data.Data (Data.Data'First .. Data.Data'First + Copy_Len - 1);
        end;
        
        declare
            Hdr : Msg_Header;
            for Hdr'Address use Msg_Arr'Address;
        begin
            Msg_Type := Hdr.MsgType;
        end;

        if Self.Is_Master then
            if Msg_Type = SYNCPLEASE then
                declare
                    Msg : constant Syncplease_Msg := Array_To_Sp (Msg_Arr);
                    S_Msg : Sync_Msg;
                    F_Msg : Follow_Up_Msg;
                begin
                    if Self.syncing then return; end if;
                    Self.syncing := True;
                    Self.Cur_Slave := Msg.Hdr.Src_Id;
                    Self.Seq := Self.Seq + 1;
                    
                    S_Msg.Hdr.MsgType := SYNC;
                    S_Msg.Hdr.Seq_Id := Self.Seq;
                    S_Msg.Requester := Self.Cur_Slave;
                    S_Msg.Origin_Ts := 0;
                    
                    Put_Line ("[MASTER 1] <- SYNCPLEASE (from VM" & To_Id (Self.Cur_Slave) & ") | => Iniciando rodada, enviando SYNC");
                    B := Self.nic.send (Broadcast.Paddr, PROTO_PTP, Sync_To_Array (S_Msg));
                    Self.T1 := Now_Ts;
                    
                    F_Msg.Hdr.MsgType := FOLLOW_UP;
                    F_Msg.Hdr.Seq_Id := Self.Seq;
                    F_Msg.Requester := Self.Cur_Slave;
                    F_Msg.Precise_Origin_Ts := Self.T1;
                    B := Self.nic.send (Broadcast.Paddr, PROTO_PTP, Follow_To_Array (F_Msg));
                end;
            elsif Msg_Type = DELAY_REQ then
                declare
                    Msg : constant Delay_Req_Msg := Array_To_DReq (Msg_Arr);
                    Resp : Delay_Resp_Msg;
                begin
                    if not Self.syncing or else Msg.Hdr.Seq_Id /= Self.Seq then return; end if;
                    
                    Resp.Hdr.MsgType := DELAY_RESP;
                    Resp.Hdr.Seq_Id := Self.Seq;
                    Resp.Requester := Self.Cur_Slave;
                    Resp.Receive_Ts := Now_Ts; -- mock T4
                    
                    Put_Line ("[MASTER 1] <- DELAY_REQ (from VM" & To_Id (Self.Cur_Slave) & ") | => Respondendo DELAY_RESP");
                    B := Self.nic.send (Broadcast.Paddr, PROTO_PTP, DResp_To_Array (Resp));
                    Self.syncing := False;
                end;
            end if;
        else
            if Msg_Type = SYNC then
                declare
                    Msg : constant Sync_Msg := Array_To_Sync (Msg_Arr);
                begin
                    if Self.State /= WAIT_SYNC then return; end if;
                    
                    if Msg.Requester.Paddr /= Self.nic.addr then
                        Self.My_Round := False;
                        Put_Line ("[SLAVE" & To_Id ((Paddr => Self.nic.addr, Port_Num => 0)) & "] <- SYNC (target VM" & To_Id (Msg.Requester) & ") | Action: Escuta Passiva");
                    else
                        Self.My_Round := True;
                        Put_Line ("[SLAVE" & To_Id ((Paddr => Self.nic.addr, Port_Num => 0)) & "] <- SYNC (target VM" & To_Id (Msg.Requester) & ") | Action: Aguardando FOLLOW_UP...");
                    end if;
                    
                    Self.Seq := Msg.Hdr.Seq_Id;
                    Self.T2 := Now_Ts; -- mock
                    Self.State := WAIT_FOLLOW_UP;
                    Self.Time_Since_Last := 0;
                end;
            elsif Msg_Type = FOLLOW_UP then
                declare
                    Msg : constant Follow_Up_Msg := Array_To_FUp (Msg_Arr);
                    Req : Delay_Req_Msg;
                begin
                    if Self.State /= WAIT_FOLLOW_UP or else Msg.Hdr.Seq_Id /= Self.Seq then return; end if;
                    
                    Self.T1 := Msg.Precise_Origin_Ts;
                    if not Self.My_Round then
                        Put_Line ("[SLAVE" & To_Id ((Paddr => Self.nic.addr, Port_Num => 0)) & "] <- FOLLOW_UP (target VM" & To_Id (Msg.Requester) & ") | Action: Usando Mean_Delay (Passivo)");
                        Self.State := WAIT_SYNC;
                        Self.Time_Since_Last := 0;
                    else
                        Req.Hdr.MsgType := DELAY_REQ;
                        Req.Hdr.Seq_Id := Self.Seq;
                        Req.Hdr.Src_Id := (Paddr => Self.nic.addr, Port_Num => 0);
                        
                        Put_Line ("[SLAVE" & To_Id ((Paddr => Self.nic.addr, Port_Num => 0)) & "] <- FOLLOW_UP (target VM" & To_Id (Msg.Requester) & ") | Action: Enviando DELAY_REQ...");
                        B := Self.nic.send (Broadcast.Paddr, PROTO_PTP, DReq_To_Array (Req));
                        Self.T3 := Now_Ts;
                        Self.State := WAIT_DELAY_RESP;
                        Self.Time_Since_Last := 0;
                    end if;
                end;
            elsif Msg_Type = DELAY_RESP then
                declare
                    Msg : constant Delay_Resp_Msg := Array_To_DResp (Msg_Arr);
                    Diff_Ms_D, Diff_Sm_D : Timestamp;
                begin
                    if Self.State /= WAIT_DELAY_RESP or else Msg.Hdr.Seq_Id /= Self.Seq then return; end if;
                    
                    if Msg.Requester.Paddr = Self.nic.addr then
                        Self.T4 := Msg.Receive_Ts;
                        Diff_Ms_D := Self.T2 - Self.T1;
                        Diff_Sm_D := Self.T4 - Self.T3;
                        Self.Mean_Delay := (Diff_Ms_D + Diff_Sm_D) / 2;
                        Self.Have_Delay := True;
                        
                        Put_Line ("[SLAVE" & To_Id ((Paddr => Self.nic.addr, Port_Num => 0)) & "] <- DELAY_RESP | Action: Sincronizando relogio");
                        Update_Kernel_Clock (Self, Self.T1, Self.T2, Self.T3, Self.T4, -1);
                        Self.State := WAIT_SYNC;
                        Self.My_Round := False;
                        Self.Time_Since_Last := 0;
                    end if;
                end;
            end if;
        end if;
    end Update;

    procedure Init (Self : aliased in out ptpn; Is_Master : Boolean := False) is
    begin
        Self.Is_Master := Is_Master;
        Self.nic.init;
        Self.nic.Attach (Self'Unchecked_Access, relib.ethernet.PROTO_PTP);
        if not Is_Master then
            Self.Timer.Start (Self'Address);
        end if;
    end Init;

    function To_ptpn_Access is new Ada.Unchecked_Conversion (System.Address, ptpn_Access);

    task body Timer_Task is
        Owner : ptpn_Access := null;
        Msg   : Syncplease_Msg;
        B     : Integer;
        pragma Unreferenced (B);
    begin
        accept Start (Ow : System.Address) do
            Owner := To_ptpn_Access (Ow);
        end Start;

        loop
            Owner.Time_Since_Last := Owner.Time_Since_Last + 100;
            
            if Owner.State = WAIT_SYNC and then Owner.Time_Since_Last >= 1000 then
                Owner.Sp_Seq := Owner.Sp_Seq + 1;
                Msg.Hdr.MsgType := SYNCPLEASE;
                Msg.Hdr.Seq_Id := Owner.Sp_Seq;
                Msg.Hdr.Src_Id := (Paddr => Owner.nic.addr, Port_Num => 0);
                
                Put_Line ("[SLAVE" & To_Id ((Paddr => Owner.nic.addr, Port_Num => 0)) & "] => Disparando SYNCPLEASE (to MASTER)");
                B := Owner.nic.send (Broadcast.Paddr, PROTO_PTP, Sp_To_Array (Msg));
                Owner.My_Round := True;
                Owner.Time_Since_Last := 0;
            elsif Owner.State /= WAIT_SYNC and then Owner.Time_Since_Last >= 5000 then
                Owner.State := WAIT_SYNC;
                Owner.My_Round := False;
                Owner.Time_Since_Last := 1000;
            end if;
            delay 0.1;
        end loop;
    end Timer_Task;
end relib.ptpnode;
