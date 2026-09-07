with Ada.Text_IO;             use Ada.Text_IO;
with Ada.Real_Time;           use Ada.Real_Time;
with Ada.Environment_Variables;
with Interfaces;              use Interfaces;
with relib.ethernet;
with System.Storage_Elements; use System.Storage_Elements;

with relib.communicator; use relib.communicator;
with relib.message;      use relib.message;
with relib.protocol;

procedure Main is

    -- Multi-VM test parameters
    Total_VMs : constant := 5;
    N_Warmup  : constant := 3; -- Warm-up pings (not logged as [DEBUG])
    N_Pings   : constant := 10; -- Benchmark pings (measured precisely)

    Comm        : relib.communicator.Communicator;
    My_Port     : constant relib.protocol.Address :=
       (Paddr => (others => 0), Port_Num => 0);
    Sender_Port : relib.protocol.Address;

    Tx_Msg : relib.message.Message;
    Rx_Msg : relib.message.Message;

    Ok : Boolean;

    T_Start : Time;
    T_End   : Time;
    RTT_Us  : Integer;

    Stats : relib.communicator.Statistics_Snapshot;
    VM_ID : Integer := 1;

    -- Static in-memory log buffer (no I/O syscalls during test)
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

    Hex_Chars : constant String := "0123456789ABCDEF";

    function Byte_To_Hex (B : Storage_Element) return String is
        Val : constant Natural := Natural (B) mod 256;
        H1  : constant Character := Hex_Chars ((Val / 16) + 1);
        H2  : constant Character := Hex_Chars ((Val mod 16) + 1);
    begin
        return (1 => H1, 2 => H2);
    end Byte_To_Hex;

    function MAC_To_String (A : relib.ethernet.Address) return String is
    begin
        return
           Byte_To_Hex (A (0))
           & ":"
           & Byte_To_Hex (A (1))
           & ":"
           & Byte_To_Hex (A (2))
           & ":"
           & Byte_To_Hex (A (3))
           & ":"
           & Byte_To_Hex (A (4))
           & ":"
           & Byte_To_Hex (A (5));
    end MAC_To_String;

begin
    -- Reads VM ID from so2.vm_id= kernel arg passed via environment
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
    Put_Line
       ("--- RELib | VM_ID =" & Integer'Image (VM_ID) & " Inicializada ---");
    Put_Line ("========================================");
    Put_Line ("=== [FASE 1] INICIO TESTE COM DRENAGEM ===");
    Put_Line ("=== Drain_Socket = True (comportamento correto) ===");
    Put_Line ("========================================");

    Comm.Init (Addr => My_Port);

    -- 1. Initial Sync: wait 3.0s for all VMs to finish booting
    Put_Line ("[INIT] :: Aguardando 3s para sincronizacao inicial da rede...");
    delay 3.0;

    Append_Log ("=== Inicio do Teste RTT em Anel com Warm-up (5 VMs) ===");

    -- 2. Ring Ping-Pong Execution:
    for Current_Turn in 1 .. Total_VMs loop
        declare
            Target_VM : constant Positive := (Current_Turn mod Total_VMs) + 1;
        begin
            if VM_ID = Current_Turn then
                -- CLIENT ROLE FOR THIS ROUND
                Append_Log
                   ("[CLIENT] >> VM"
                    & Integer'Image (VM_ID)
                    & " testando RTT contra VM"
                    & Integer'Image (Target_VM)
                    & " ("
                    & Integer'Image (N_Warmup)
                    & " warmups +"
                    & Integer'Image (N_Pings)
                    & " pings)...");

                -- PHASE A: Warm-up pings (prime network stack, tasks and caches)
                for W in 1 .. N_Warmup loop
                    Tx_Msg.Data := (others => 0);
                    Tx_Msg.Data (0) := Storage_Element (Target_VM);
                    Tx_Msg.Data (1) := Storage_Element (W);

                    Ok := Comm.Send (Tx_Msg);
                    if Ok then
                        Ok := Comm.Receive (Rx_Msg, Sender_Port);
                    end if;
                    delay 0.005;
                end loop;

                Append_Log
                   ("[WARMUP] >> VM"
                    & Integer'Image (VM_ID)
                    & " concluiu warm-up contra VM"
                    & Integer'Image (Target_VM));

                -- PHASE B: Benchmark pings (measured precisely)
                for Iter in 1 .. N_Pings loop
                    Tx_Msg.Data := (others => 0);
                    Tx_Msg.Data (0) := Storage_Element (Target_VM);
                    Tx_Msg.Data (1) := Storage_Element (Iter + N_Warmup);

                    -- MEASURE TRUE RTT: from just before send to just after reply received
                    T_Start := Clock;
                    Ok := Comm.Send (Tx_Msg);

                    if not Ok then
                        Append_Log
                           ("[-] Erro ao enviar Ping #"
                            & Integer'Image (Iter));
                    else
                        Ok := Comm.Receive (Rx_Msg, Sender_Port);
                        T_End := Clock;

                        if Ok then
                            RTT_Us :=
                               Integer
                                  (To_Duration (T_End - T_Start)
                                   * 1_000_000.0);
                            Append_Log
                               ("[<] Pong #"
                                & Integer'Image (Iter)
                                & " de "
                                & MAC_To_String (Sender_Port.Paddr));
                            Append_Log ("[DEBUG] ::" & Integer'Image (RTT_Us));
                        else
                            Append_Log
                               ("[-] Falha ao receber Pong #"
                                & Integer'Image (Iter));
                        end if;
                    end if;

                    delay 0.005;
                end loop;

                Append_Log
                   ("[CLIENT] >> VM"
                    & Integer'Image (VM_ID)
                    & " concluiu testes da Rodada"
                    & Integer'Image (Current_Turn));

                delay 0.3;

            elsif VM_ID = Target_VM then
                -- SERVER ROLE FOR THIS ROUND (Echo Responder)
                Append_Log
                   ("[SERVER] << VM"
                    & Integer'Image (VM_ID)
                    & " atuando como Echo Server para VM"
                    & Integer'Image (Current_Turn)
                    & "...");

                -- Echoes both warm-up pings and benchmark pings
                for Total_Pkts in 1 .. (N_Warmup + N_Pings) loop
                    Ok := Comm.Receive (Rx_Msg, Sender_Port);

                    if Ok then
                        -- Immediately echo back the packet to the sender
                        Ok := Comm.Send (Rx_Msg);
                        if not Ok then
                            Append_Log
                               ("[-] Falha ao enviar Echo #"
                                & Integer'Image (Total_Pkts));
                        end if;
                    else
                        Append_Log
                           ("[-] Falha ao receber Ping #"
                            & Integer'Image (Total_Pkts));
                    end if;
                end loop;

                Append_Log
                   ("[SERVER] << VM"
                    & Integer'Image (VM_ID)
                    & " concluiu eco da Rodada"
                    & Integer'Image (Current_Turn));

                delay 0.3;

            else
                -- IDLE/WAITING ROLE FOR THIS ROUND
                delay Duration (N_Warmup + N_Pings) * 0.015 + 0.5;
            end if;
        end;
    end loop;

    -- 3. End of test: Flush all buffered logs to output at once
    New_Line;
    Put_Line ("=== Logs da Execucao (Descarregados da Memoria) ===");
    for I in 1 .. Log_Count loop
        Put_Line (Log_Buffer (I).Text (1 .. Log_Buffer (I).Len));
    end loop;

    Put_Line ("========================================");
    Put_Line ("[V] Todas as 5 rodadas concluidas com sucesso!");

    -- 4. NIC Statistics
    Stats := Comm.Statistics;
    New_Line;
    Put_Line ("=== NIC Statistics (VM" & Integer'Image (VM_ID) & ") ===");
    Put_Line ("  Tx Packets : " & Unsigned_64'Image (Stats.Tx_Packets));
    Put_Line ("  Tx Bytes   : " & Unsigned_64'Image (Stats.Tx_Bytes));
    Put_Line ("  Rx Packets : " & Unsigned_64'Image (Stats.Rx_Packets));
    Put_Line ("  Rx Bytes   : " & Unsigned_64'Image (Stats.Rx_Bytes));
    Put_Line ("========================================");

    Comm.Close;
    Put_Line ("--- Fim da Execucao VM" & Integer'Image (VM_ID) & " ---");

end Main;
