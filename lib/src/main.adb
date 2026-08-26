with Ada.Text_IO;               use Ada.Text_IO;
with Ada.Real_Time;             use Ada.Real_Time;
with Ada.Environment_Variables;
with Interfaces;                use Interfaces;
with relib.ethernet;
with System.Storage_Elements;   use System.Storage_Elements;

with relib.communicator;        use relib.communicator;
with relib.message;             use relib.message;
with relib.protocol;

procedure Main is

    -- Multi-VM test parameters
    Total_VMs        : constant := 5;
    Packets_Per_Turn : constant := 6;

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

    Stats : relib.ethernet.Statistics_Snapshot;
    VM_ID : Integer := 1;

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
        return Byte_To_Hex (A (0)) & ":" &
               Byte_To_Hex (A (1)) & ":" &
               Byte_To_Hex (A (2)) & ":" &
               Byte_To_Hex (A (3)) & ":" &
               Byte_To_Hex (A (4)) & ":" &
               Byte_To_Hex (A (5));
    end MAC_To_String;

    function Payload_To_String (Data : Storage_Array) return String is
        Result : String (1 .. Natural (Data'Length));
        Idx    : Positive := 1;
        C      : Character;
    begin
        for I in Data'Range loop
            if Natural (Data (I)) in 32 .. 126 then
                C := Character'Val (Natural (Data (I)));
            else
                C := '.';
            end if;
            Result (Idx) := C;
            Idx := Idx + 1;
        end loop;
        return Result;
    end Payload_To_String;

begin
    -- Reads VM ID from so2.vm_id= kernel arg passed via environment
    declare
        S : constant String :=
              Ada.Environment_Variables.Value ("SO2_VM_ID", "1");
    begin
        VM_ID := Integer'Value (S);
    exception
        when others => VM_ID := 1;
    end;

    Put_Line ("========================================");
    Put_Line ("--- RELib | VM_ID =" & Integer'Image (VM_ID) & " Inicializada ---");
    Put_Line ("========================================");

    Comm.Init (Addr => My_Port);

    -- 1. Initial Sync: wait 3.0s for all VMs to finish booting
    Put_Line ("[INIT] Aguardando 3s para sincronizacao inicial da rede...");
    delay 3.0;

    -- 2. Turn-based broadcast execution: each VM takes turns broadcasting
    for Current_Turn in 1 .. Total_VMs loop

        if VM_ID = Current_Turn then
            -- TRANSMIT TURN
            Put_Line ("[TX-TURN] >> VM" & Integer'Image (VM_ID) &
                      " transmitindo" & Integer'Image (Packets_Per_Turn) &
                      " pacotes (Turno" & Integer'Image (Current_Turn) & ")...");

            for Pkt_Idx in 1 .. Packets_Per_Turn loop
                declare
                    Msg_Text : constant String :=
                      "From VM" & Integer'Image (VM_ID) & " #" & Integer'Image (Pkt_Idx);
                begin
                    Tx_Msg.Data := (others => 0);
                    for I in Msg_Text'Range loop
                        Tx_Msg.Data (Storage_Offset (I - Msg_Text'First)) :=
                          Storage_Element (Character'Pos (Msg_Text (I)));
                    end loop;

                    Ok := Comm.Send (Tx_Msg);

                    if Ok then
                        Put_Line ("[>] Pacote #" & Integer'Image (Pkt_Idx) & " transmitido.");
                    else
                        Put_Line ("[-] Erro ao transmitir pacote #" & Integer'Image (Pkt_Idx));
                    end if;
                end;

                delay 0.1;
            end loop;

            Put_Line ("[TX-TURN] >> VM" & Integer'Image (VM_ID) &
                      " concluiu envios do Turno" & Integer'Image (Current_Turn));

            -- Pause to let peers finish processing
            delay 0.4;

        else
            -- RECEIVE TURN
            Put_Line ("[RX-TURN] << VM" & Integer'Image (VM_ID) &
                      " ouvindo" & Integer'Image (Packets_Per_Turn) &
                      " pacotes da VM" & Integer'Image (Current_Turn) & "...");

            for Pkt_Idx in 1 .. Packets_Per_Turn loop
                T_Start := Clock;
                Ok := Comm.Receive (Rx_Msg, Sender_Port);
                T_End := Clock;

                if Ok then
                    RTT_Us := Integer (To_Duration (T_End - T_Start) * 1_000_000.0);
                    Put_Line ("[<] Recebido de " & MAC_To_String (Sender_Port.Paddr) &
                              " | Payload: """ & Payload_To_String (Rx_Msg.Data) & """");
                    Put_Line ("[DEBUG] ::" & Integer'Image (RTT_Us));
                else
                    Put_Line ("[-] Falha ao receber pacote #" & Integer'Image (Pkt_Idx) &
                              " no Turno" & Integer'Image (Current_Turn));
                end if;
            end loop;

        end if;

    end loop;

    Put_Line ("========================================");
    Put_Line ("[V] Todas as 5 rodadas concluidas com sucesso!");

    -- 3. NIC Statistics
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
