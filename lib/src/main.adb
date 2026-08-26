with Ada.Text_IO;             use Ada.Text_IO;
with Ada.Real_Time;           use Ada.Real_Time;
with Interfaces;              use Interfaces;
with relib.ethernet;
with System.Storage_Elements; use System.Storage_Elements;

with relib.communicator; use relib.communicator;
with relib.message;      use relib.message;
with relib.protocol;

procedure Main is

    -- Ponto de comunicacao do agente (tudo roda por baixo dele)
    Comm        : relib.communicator.Communicator;
    My_Port     : constant relib.protocol.Address := (paddr => (others => 0), port_num => 0);
    Sender_Port : relib.protocol.Address;

    -- Mensagens da Etapa 1
    Tx_Msg : relib.message.Message;
    Rx_Msg : relib.message.Message;

    Test_String : constant String := "Ping Loopback - Etapa 1";
    Ok          : Boolean;

    -- Latency measurement
    T_Start : Time;
    T_End   : Time;
    RTT_Us  : Integer;

    -- Stats snapshot
    Stats : relib.ethernet.Statistics_Snapshot;

    Log_File : File_Type;

begin
    Put_Line ("--- Init Test ---");

    -- 1. Initializes the communication endpoint
    Comm.Init (Addr => My_Port);

    -- 2. Mounts the message payload
    for I in Test_String'Range loop
        Tx_Msg.Data (Storage_Offset (I - Test_String'First)) := Storage_Element (Character'Pos (Test_String (I)));
    end loop;

    -- 3. Prepares the log file (opens or creates)
    begin
        Open (Log_File, Append_File, "logs/latencias.log");
    exception
        when Name_Error => Create (Log_File, Out_File, "logs/latencia.log");
    end;

    -- 4. Sends N pings in a loop
    Put_Line ("[>] Iniciando loopback de 5 mensagens...");

    for Iteration in 1 .. 5 loop
        T_Start := Clock;
        Ok := Comm.Send (Tx_Msg);

        if not Ok then
            Put_Line ("[-] Erro ao enviar na iteracao" & Integer'Image (Iteration));
            exit;
        end if;

        for Jteration in 1 .. 1 loop
            Ok := Comm.Receive (Rx_Msg, Sender_Port);
            T_End := Clock;

            if Ok then
                RTT_Us := Integer (To_Duration (T_End - T_Start) * 1_000_000.0);
                Put_Line (Log_File, Integer'Image (RTT_Us));
            else
                Put_Line ("[-] Falha ao receber mensagem na iteracao" & Integer'Image (Iteration) & "-" & Integer'Image (Jteration));
                exit;
            end if;
        end loop;
    end loop;

    Close (Log_File);
    Put_Line ("[V] 10 mensagens enviadas e recebidas com sucesso!");

    -- 5. Collect statistics and display summary
    Stats := Comm.Statistics;

    New_Line;
    Put_Line ("=== NIC Statistics ===");
    Put_Line ("  Tx Packets : " & Unsigned_64'Image (Stats.Tx_Packets));
    Put_Line ("  Tx Bytes   : " & Unsigned_64'Image (Stats.Tx_Bytes));
    Put_Line ("  Rx Packets : " & Unsigned_64'Image (Stats.Rx_Packets));
    Put_Line ("  Rx Bytes   : " & Unsigned_64'Image (Stats.Rx_Bytes));
    Put_Line ("======================");

    -- 6. Closes the endpoint
    Comm.Close;
    Put_Line ("--- Teste Concluido ---");

end Main;
