with Ada.Unchecked_Conversion;
with System;
with Ada.Text_IO; use Ada.Text_IO;
with relib.ethernet; use type relib.ethernet.PhysicalAddress;
with System.Storage_Elements; use System.Storage_Elements;

package body PTP_FSM is

   -- Funcoes para interagir com o mdulo do kernel /dev/ptp
   -- (Conforme o main.c do kernel module q expoe ada_write_pair, ou usar sysfs.
   -- Como relib em userspace, idealmente abriramos /dev/ptp e escreveriamos a dupla.)

   function To_Id (A : relib.messages.Address) return String is
   begin
      return Integer'Image(Integer(A.Paddr(5)));
   end To_Id;

   subtype Msg_Buffer is Storage_Array (1 .. 64);
   function Sync_To_Array is new
     Ada.Unchecked_Conversion (Sync_Msg, Msg_Buffer);
   function Follow_To_Array is new
     Ada.Unchecked_Conversion (Follow_Up_Msg, Msg_Buffer);
   function DReq_To_Array is new
     Ada.Unchecked_Conversion (Delay_Req_Msg, Msg_Buffer);
   function DResp_To_Array is new
     Ada.Unchecked_Conversion (Delay_Resp_Msg, Msg_Buffer);
   function Sp_To_Array is new
     Ada.Unchecked_Conversion (Syncplease_Msg, Msg_Buffer);

   -- Retorna um timestamp mock (em userspace seria clock_gettime, aqui simplificado)
   function Now_Ts return PTP_Timestamp is
   begin
      return 123456789; -- STUB: substituir por leitura do clock real
   end Now_Ts;

   procedure Update_Kernel_Clock (T1, T2, T3, T4 : PTP_Timestamp) is
      Offset : PTP_Timestamp;
   begin
      -- offset = ((t2 - t1) - (t4 - t3)) / 2
      -- Para simplificar os tipos `mod 2**64` em Ada que no podem ficar negativos,
      -- fazemos uma conta cuidadosa ou convertemos para inteiro com sinal.
      -- Aqui chamariamos write() em /dev/ptp.
      Put_Line ("[CLOCK] Offset sincronizado via driver.");
   end Update_Kernel_Clock;

   -------------------------------------------------------------
   -- MESTRE (MASTER)
   -------------------------------------------------------------
   protected body Master_Node is

      procedure Set_Communicator
        (Comm : Communicator_Access) is
      begin
         Comm_Ptr := Comm;
      end Set_Communicator;

      procedure On_Syncplease
        (Msg : in Syncplease_Msg; Sender : in relib.messages.Address)
      is
         S_Msg : Sync_Msg;
         F_Msg : Follow_Up_Msg;
         T1    : PTP_Timestamp;
         B     : Boolean;
      begin
         -- CONTROLE DE CONCORRNCIA E BLOQUEIO ORIENTADO A EVENTOS
         -- Ignora qualquer syncplease se j estivermos em uma rodada
         if Is_Syncing then
            return;
         end if;

         Is_Syncing := True;
         Cur_Slave := Msg.Hdr.Src_Id;
         Seq := Seq + 1;

         -- 1. Envia Sync
         S_Msg.Hdr.MsgType := SYNC;
         S_Msg.Hdr.Seq_Id := Seq;
         S_Msg.Requester := Cur_Slave;
         S_Msg.Origin_Ts := 0;

         Put_Line ("[MASTER 1] <- SYNCPLEASE (from VM" & To_Id(Cur_Slave) & ") | => Iniciando rodada, enviando SYNC");
         B := Comm_Ptr.Send (Sync_To_Array (S_Msg));
         T1 := Now_Ts; -- t1: instante de sada do Sync

         -- 2. Envia Follow_Up com o t1 real
         F_Msg.Hdr.MsgType := FOLLOW_UP;
         F_Msg.Hdr.Seq_Id := Seq;
         F_Msg.Requester := Cur_Slave;
         F_Msg.Precise_Origin_Ts := T1;

         B := Comm_Ptr.Send (Follow_To_Array (F_Msg));
      end On_Syncplease;

      procedure On_Delay_Req (Msg : in Delay_Req_Msg; T4 : in PTP_Timestamp) is
         Resp : Delay_Resp_Msg;
         B    : Boolean;
      begin
         -- S responde ao Delay_Req da rodada atual e do escravo certo
         if not Is_Syncing or else Msg.Hdr.Seq_Id /= Seq then
            return;
         end if;

         -- 4. Recebeu Delay_Req no instante T4, responde com Delay_Resp
         Resp.Hdr.MsgType := DELAY_RESP;
         Resp.Hdr.Seq_Id := Seq;
         Resp.Requester := Cur_Slave;
         Resp.Receive_Ts := T4;

         Put_Line ("[MASTER 1] <- DELAY_REQ (from VM" & To_Id(Cur_Slave) & ") | => Respondendo DELAY_RESP");
         B := Comm_Ptr.Send (DResp_To_Array (Resp));

         -- DESTRAVAMENTO
         -- A flag is_syncing volta para false no final do protocolo
         Is_Syncing := False;
      end On_Delay_Req;

   end Master_Node;

   -------------------------------------------------------------
   -- ESCRAVO (SLAVE)
   -------------------------------------------------------------
   protected body Slave_Node is

      procedure Set_Communicator
        (Comm    : Communicator_Access;
         My_Addr : relib.messages.Address) is
      begin
         Comm_Ptr := Comm;
         My_Address := My_Addr;
      end Set_Communicator;

      procedure Set_Interval (X_Ms : Integer) is
      begin
         Interval_Ms := X_Ms;
      end Set_Interval;

      procedure On_Timer_Tick is
         Msg : Syncplease_Msg;
         B   : Boolean;
      begin
         if Comm_Ptr = null then
             return;
         end if;
         Time_Since_Last :=
           Time_Since_Last + 100; -- tick timer fictcio de 100ms

         if State = WAIT_SYNC and then Time_Since_Last >= Interval_Ms then
            -- Envia um syncplease para iniciar a sincronizao
            Sp_Seq := Sp_Seq + 1;
            Msg.Hdr.MsgType := SYNCPLEASE;
            Msg.Hdr.Seq_Id := Sp_Seq;
            Msg.Hdr.Src_Id := My_Address;

            Put_Line ("[SLAVE" & To_Id(My_Address) & "] => Disparando SYNCPLEASE (to MASTER)");
            B := Comm_Ptr.Send (Sp_To_Array (Msg));
            My_Round := True;
            Time_Since_Last := 0;

         elsif State /= WAIT_SYNC and then Time_Since_Last >= 500 then
            -- Timeout de segurana para o protocolo preso no meio do caminho
            State := WAIT_SYNC;
            My_Round := False;
            Time_Since_Last :=
              Interval_Ms; -- Fora tentativa imediata no prximo tick
         end if;
      end On_Timer_Tick;

      procedure On_Sync (Msg : in Sync_Msg; T2_Instant : in PTP_Timestamp) is
      begin
         if State /= WAIT_SYNC then
            return;
         end if;

         -- Otimizao de Escuta Passiva (Passive Sync):
         -- Se a mensagem Sync for para outro Escravo, ns aproveitamos!
         if Msg.Requester.Paddr /= My_Address.Paddr then
            My_Round := False;
            Put_Line ("[SLAVE" & To_Id(My_Address) & "] <- SYNC (target VM" & To_Id(Msg.Requester) & ") | Action: Escuta Passiva");
         else
            My_Round := True;
            Put_Line ("[SLAVE" & To_Id(My_Address) & "] <- SYNC (target VM" & To_Id(Msg.Requester) & ") | Action: Aguardando FOLLOW_UP...");
         end if;

         Seq := Msg.Hdr.Seq_Id;
         T2 := T2_Instant;

          State := WAIT_FOLLOW_UP;
         Time_Since_Last := 0; -- Reseta o timer interno
      end On_Sync;

      procedure On_Follow_Up (Msg : in Follow_Up_Msg) is
         Req : Delay_Req_Msg;
         B   : Boolean;
      begin
         if State /= WAIT_FOLLOW_UP or else Msg.Hdr.Seq_Id /= Seq then
            return;
         end if;

         T1 := Msg.Precise_Origin_Ts;

         if not My_Round then
            -- Escuta Passiva: Como no o nosso round, no enviamos Delay_Req.
            -- Usamos o atraso (Mean_Delay) medido no passado para atualizar o relgio.
            Put_Line ("[SLAVE" & To_Id(My_Address) & "] <- FOLLOW_UP (target VM" & To_Id(Msg.Requester) & ") | Action: Usando Mean_Delay (Passivo)");
            if Have_Delay then
               -- Aplica a correo local usando T1 e T2 e Mean_Delay
               -- Update_Kernel_Clock(...)
               null;
            end if;

            State := WAIT_SYNC;
            Time_Since_Last := 0; -- Evita mandar um syncplease desnecessrio

         else
            -- ROUND ATIVO: Devemos mandar um Delay_Req
            Req.Hdr.MsgType := DELAY_REQ;
            Req.Hdr.Seq_Id := Seq;
            Req.Hdr.Src_Id := My_Address;

            Put_Line ("[SLAVE" & To_Id(My_Address) & "] <- FOLLOW_UP (target VM" & To_Id(Msg.Requester) & ") | Action: Enviando DELAY_REQ...");
            B := Comm_Ptr.Send (DReq_To_Array (Req));
            T3 := Now_Ts;

            State := WAIT_DELAY_RESP;
            Time_Since_Last := 0;
         end if;
      end On_Follow_Up;

      procedure On_Delay_Resp (Msg : in Delay_Resp_Msg) is
         Diff_Ms_D, Diff_Sm_D : PTP_Timestamp;
      begin
         if State /= WAIT_DELAY_RESP or else Msg.Hdr.Seq_Id /= Seq then
            return;
         end if;

         -- Se a resposta for para mim...
         if Msg.Requester.Paddr = My_Address.Paddr then
            T4 := Msg.Receive_Ts;

            -- Salvamos o atraso mdio da rede para escutas passivas futuras
            -- Mean_Delay = ((T2-T1) + (T4-T3)) / 2
            Diff_Ms_D := T2 - T1;
            Diff_Sm_D := T4 - T3;
            Mean_Delay := (Diff_Ms_D + Diff_Sm_D) / 2;
            Have_Delay := True;

            Put_Line ("[SLAVE" & To_Id(My_Address) & "] <- DELAY_RESP | Action: Sincronizando relogio");
            Update_Kernel_Clock (T1, T2, T3, T4);

            State := WAIT_SYNC;
            My_Round := False;
            Time_Since_Last := 0;
         end if;
      end On_Delay_Resp;

   end Slave_Node;

end PTP_FSM;
