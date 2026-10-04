with Ada.Text_IO;             use Ada.Text_IO;
with Ada.Real_Time;           use Ada.Real_Time;
with Ada.Environment_Variables;
with Interfaces;              use Interfaces;
with relib.ethernet;
with System.Storage_Elements; use System.Storage_Elements;

with relib.communicator;

with relib.protocol;
with relib.nic;
with relib.messages;
with relib.engine.NetEngine;

procedure Main is

    Total_VMs : constant := 5;
    N_Warmup  : constant := 3;
    N_Pings   : constant := 1;
    N_Rings   : constant := 50;

    -- Barrier for enforcing a cooler sync
    Barrier_Marker : constant Storage_Element := 16#AA#;

    package Net_NIC_Pkg is new relib.nic (Engine => relib.engine.NetEngine.NetEngine);
    package Net_Proto_Pkg is new relib.protocol (nic => Net_NIC_Pkg);
    package Net_Comm_Pkg is new relib.communicator (Protocol => Net_Proto_Pkg);

    Comm        : Net_Comm_Pkg.Communicator;
    My_Port     : constant relib.messages.Address :=
       (Paddr => (others => 0), Port_Num => 0);
    Sender_Port : relib.messages.Address;

    Tx_Msg : Storage_Array (0 .. 30);
    Rx_Msg : Storage_Array (0 .. 30);

    Ok : Boolean;

    T_Start     : Time;
    T_End       : Time;
    RTT_Us      : Integer;
    Round_Start : Time;

    Stats : Net_Comm_Pkg.Statistics_Snapshot;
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

    Hex_Chars : constant String := "0123456789ABCDEF";

    function Byte_To_Hex (B : Storage_Element) return String is
        Val : constant Natural := Natural (B) mod 256;
        H1  : constant Character := Hex_Chars ((Val / 16) + 1);
        H2  : constant Character := Hex_Chars ((Val mod 16) + 1);
    begin
        return (1 => H1, 2 => H2);
    end Byte_To_Hex;

    function MAC_To_String (A : relib.ethernet.PhysicalAddress) return String is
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

    procedure Barrier_Wait is
        Seen  : array (1 .. Total_VMs) of Boolean := (others => False);
        Count : Natural := 1;
        Heard : Natural;
    begin
        Seen (VM_ID) := True;

        Tx_Msg := (others => 0);
        Tx_Msg (0) := Storage_Element (VM_ID);
        Tx_Msg (1) := Barrier_Marker;
        Ok := Comm.Send (Tx_Msg);

        while Count < Total_VMs loop
            Ok := Comm.Receive (Rx_Msg, Sender_Port);

            if Ok and then Rx_Msg (1) = Barrier_Marker then
                Heard := Natural (Rx_Msg (0));

                if Heard in 1 .. Total_VMs and then not Seen (Heard) then
                    Seen (Heard) := True;
                    Count := Count + 1;

                    Tx_Msg := (others => 0);
                    Tx_Msg (0) := Storage_Element (VM_ID);
                    Tx_Msg (1) := Barrier_Marker;
                    Ok := Comm.Send (Tx_Msg);
                end if;
            end if;
        end loop;

        Append_Log ("[BARRIER] VM" & Integer'Image (VM_ID) & " sincronizada.");
    end Barrier_Wait;

    -- Receive to reject residual HELLO's
    function Receive_Ring
       (Msg : out Storage_Array; From : out relib.messages.Address;
        Expected_Target : Storage_Element;
        Expected_Iter   : Integer := -1)
        return Boolean
    is
        Got : Boolean;
    begin
        loop
            Got := Comm.Receive (Msg, From);
            exit when not Got;
            
            if Msg (1) /= Barrier_Marker and then Msg (0) = Expected_Target then
                if Expected_Iter < 0 or else Msg (1) = Storage_Element (Expected_Iter) then
                    exit;
                end if;
            end if;
        end loop;
        return Got;
    end Receive_Ring;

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
    Put_Line
       ("--- RELib | VM_ID =" & Integer'Image (VM_ID) & " Inicializada ---");
    Put_Line ("========================================");
    Put_Line ("===   TEST 1 (5 VMs, unical pings)   ===");
    Put_Line ("========================================");

    Comm.Init (Addr => My_Port);

    Put_Line
       ("[INIT] :: Aguardando barreira de sincronizacao (all-to-all)...");
    Barrier_Wait;
    Put_Line ("[INIT] :: Barreira concluida, iniciando rodadas.");

    Round_Start := Clock;

    Append_Log ("=== Inicio do Teste RTT em Anel com Warm-up (5 VMs) ===");

    for Ring_Iter in 1 .. N_Rings loop
        for Current_Turn in 1 .. Total_VMs loop
            declare
                Target_VM : constant Positive := (Current_Turn mod Total_VMs) + 1;
            begin
                if VM_ID = Current_Turn then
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

                for W in 1 .. N_Warmup loop
                    Tx_Msg := (others => 0);
                    Tx_Msg (0) := Storage_Element (Target_VM);
                    Tx_Msg (1) := Storage_Element (W);

                    Ok := Comm.Send (Tx_Msg);
                    if Ok then
                        Ok := Receive_Ring (Rx_Msg, Sender_Port, Storage_Element (Target_VM), W);
                    end if;
                    delay 0.005;
                end loop;

                Append_Log
                   ("[WARMUP] >> VM"
                    & Integer'Image (VM_ID)
                    & " concluiu warm-up contra VM"
                    & Integer'Image (Target_VM));

                for Iter in 1 .. N_Pings loop
                    Tx_Msg := (others => 0);
                    Tx_Msg (0) := Storage_Element (Target_VM);
                    Tx_Msg (1) := Storage_Element (Iter + N_Warmup);

                    T_Start := Clock;
                    Ok := Comm.Send (Tx_Msg);

                    if not Ok then
                        Append_Log
                           ("[-] Erro ao enviar Ping #"
                            & Integer'Image (Iter));
                    else
                        Ok := Receive_Ring (Rx_Msg, Sender_Port, Storage_Element (Target_VM), Iter + N_Warmup);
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
                            --  Emit immediately so it lands in the log
                            --  before the process is killed.
                            Put_Line
                               ("[DEBUG_UNIQUEPING] ::"
                                & Integer'Image (RTT_Us));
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

            elsif VM_ID = Target_VM then
                Append_Log
                   ("[SERVER] << VM"
                    & Integer'Image (VM_ID)
                    & " atuando como Echo Server para VM"
                    & Integer'Image (Current_Turn)
                    & "...");

                for Total_Pkts in 1 .. (N_Warmup + N_Pings) loop
                    Ok := Receive_Ring (Rx_Msg, Sender_Port, Storage_Element (VM_ID));

                    if Ok then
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

            else
                null;
            end if;
        end;

        Round_Start := Round_Start + Milliseconds (1000);
        delay until Round_Start;
        end loop;
    end loop;

    New_Line;
    Put_Line ("=== Logs da Execucao (Descarregados da Memoria) ===");
    for I in 1 .. Log_Count loop
        Put_Line (Log_Buffer (I).Text (1 .. Log_Buffer (I).Len));
    end loop;

    Put_Line ("========================================");
    Put_Line ("[V] Todas as 5 rodadas concluidas com sucesso!");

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
