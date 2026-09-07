with Ada.Text_IO;             use Ada.Text_IO;
with Ada.Real_Time;           use Ada.Real_Time;
with Ada.Environment_Variables;
with Interfaces;              use Interfaces;
with System.Storage_Elements; use System.Storage_Elements;

with relib.communicator; use relib.communicator;
with relib.message;      use relib.message;
with relib.protocol;

procedure No_Drain is
    N_Pings : constant := 25;

    Comm        : relib.communicator.Communicator;
    My_Port     : constant relib.protocol.Address :=
       (Paddr => (others => 0), Port_Num => 0);
    Sender_Port : relib.protocol.Address;

    Tx_Msg : relib.message.Message;
    Rx_Msg : relib.message.Message;

    Ok : Boolean;

    T_End   : Time;
    RTT_Us  : Integer;

    Stats : relib.communicator.Statistics_Snapshot;
    VM_ID : Integer := 1;

    Max_Log_Lines : constant := 256;
    Max_Line_Len  : constant := 160;

    type Log_Entry is record
        Text : String (1 .. Max_Line_Len) := (others => ' ');
        Len  : Natural := 0;
    end record;

    type Log_Buffer_Type is array (1 .. Max_Log_Lines) of Log_Entry;
    Log_Buffer : Log_Buffer_Type;
    Log_Count  : Natural := 0;

    procedure Append_Log (Msg : in String) is
        L : Natural;
    begin
        if Log_Count < Max_Log_Lines then
            Log_Count := Log_Count + 1;
            L := Natural'Min (Msg'Length, Max_Line_Len);
            Log_Buffer (Log_Count).Text := (others => ' ');
            Log_Buffer (Log_Count).Text (1 .. L) :=
               Msg (Msg'First .. Msg'First + L - 1);
            Log_Buffer (Log_Count).Len := L;
        end if;
    end Append_Log;

begin
    declare
        S : constant String :=
           Ada.Environment_Variables.Value ("SO2_VM_ID", "1");
    begin
        VM_ID := Integer'Value (S);
    exception
        when others =>
            VM_ID := 1;
    end;

    Put_Line ("========================================");
    Put_Line ("--- RELib | VM_ID =" & Integer'Image (VM_ID) & " ---");
    Put_Line ("========================================");
    Put_Line ("=== [FASE 2] INICIO TESTE SEM DRENAGEM ===");
    Put_Line ("=== Drain_Socket = False (bug intencional) ===");
    Put_Line ("========================================");

    --  Initialize communicator with Drain => False to simulate the bug
    Comm.Init (Addr => My_Port, Drain => False);

    Put_Line ("[INIT] Aguardando 3s para sincronizacao inicial da rede...");
    delay 3.0;

    Append_Log ("=== Inicio do Teste RTT SEM DRENAGEM (3 VMs) ===");

    if VM_ID = 1 then
        -- SERVER ROLE: just receive and echo forever
        Append_Log ("[SERVER] << VM 1 aguardando pacotes para ecoar...");
        loop
            Ok := Comm.Receive (Rx_Msg, Sender_Port);
            if Ok then
                Ok := Comm.Send (Rx_Msg);
            end if;
        end loop;

    elsif VM_ID = 2 or VM_ID = 3 then
        declare
            Send_Times : array (1 .. N_Pings) of Time;
            Seq : Integer;
        begin
            -- CLIENT ROLE: Send a burst of pings to VM 1 to flood the socket buffer
            Append_Log
               ("[CLIENT] >> VM"
                & Integer'Image (VM_ID)
                & " testando contra VM 1 (Rajada de 25 pings)...");

            for Iter in 1 .. N_Pings loop
                Tx_Msg.Data := (others => 0);
                Tx_Msg.Data (0) := Storage_Element (1); -- Target is VM 1
                Tx_Msg.Data (1) := Storage_Element (Iter);

                Send_Times (Iter) := Clock;
                Ok := Comm.Send (Tx_Msg);
            end loop;

            Append_Log
               ("[CLIENT] >> VM"
                & Integer'Image (VM_ID)
                & " rajada enviada. Aguardando respostas...");

            for Iter in 1 .. N_Pings loop
                Ok := Comm.Receive (Rx_Msg, Sender_Port);
                T_End := Clock;

                if Ok then
                    Seq := Integer (Rx_Msg.Data (1));
                    if Seq >= 1 and Seq <= N_Pings then
                        RTT_Us :=
                           Integer (To_Duration (T_End - Send_Times (Seq)) * 1_000_000.0);
                        Append_Log
                           ("[<] Pong #" & Integer'Image (Seq) & " recebido.");
                        Append_Log ("[DEBUG_NODRAIN] ::" & Integer'Image (RTT_Us));
                    end if;
                end if;
            end loop;

            Append_Log
               ("[CLIENT] >> VM" & Integer'Image (VM_ID) & " concluiu testes.");
        end;
    end if;

    -- 3. End of test: Flush all buffered logs to output at once
    New_Line;
    Put_Line
       ("=== Logs da Execucao SEM DRENAGEM (Descarregados da Memoria) ===");
    for I in 1 .. Log_Count loop
        Put_Line (Log_Buffer (I).Text (1 .. Log_Buffer (I).Len));
    end loop;

    Put_Line ("========================================");
    Put_Line ("[V] Fim do teste (SEM DRENAGEM)!");

    Stats := Comm.Statistics;
    New_Line;
    Put_Line
       ("=== NIC Statistics SEM DRENAGEM (VM"
        & Integer'Image (VM_ID)
        & ") ===");
    Put_Line ("  Tx Packets : " & Unsigned_64'Image (Stats.Tx_Packets));
    Put_Line ("  Tx Bytes   : " & Unsigned_64'Image (Stats.Tx_Bytes));
    Put_Line ("  Rx Packets : " & Unsigned_64'Image (Stats.Rx_Packets));
    Put_Line ("  Rx Bytes   : " & Unsigned_64'Image (Stats.Rx_Bytes));
    Put_Line ("========================================");

    Comm.Close;
    Put_Line
       ("--- Fim da Execucao SEM DRENAGEM VM"
        & Integer'Image (VM_ID)
        & " ---");

end No_Drain;
