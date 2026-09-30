-- BCAST ALL

with Ada.Text_IO;             use Ada.Text_IO;
with Ada.Real_Time;           use Ada.Real_Time;
with Ada.Environment_Variables;
with Interfaces.C;            use Interfaces.C;
with System.Storage_Elements; use System.Storage_Elements;

with relib.communicator;
with relib.protocol;
with relib.nic;
with relib.messages;
with relib.engine.NetEngine;
with relib.engine.IPCEngine;

procedure Main is

    function fork return int;
    pragma Import (C, fork, "fork");

    Total_VMs : constant := 5;

    -- Identificadores IPC
    N_IPC     : constant := 2; -- RCU and Sensor

    -- Identificadores da Rede
    Broadcast_VM_Net : constant := 0;

    -- tipos de mensagem
    Kind_Data : constant Storage_Element := 1;
    Kind_Ack  : constant Storage_Element := 2;

    -- Offsets no payload:
    Off_Kind : constant Storage_Offset := 0;
    Off_Src  : constant Storage_Offset := 1;
    Off_Dst  : constant Storage_Offset := 2;



    VM_ID : Integer := 1;

    T_Start, T_End : Time;
    RTT_Us         : Integer;

    pid : int;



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

    if VM_ID = 1 then
        Put_Line ("========================================");
        Put_Line ("--- RELib | VM_ID =" & Integer'Image (VM_ID) & " Inicializada ---");
        Put_Line ("===  TEST 7 (Broadcast All VMs)      ===");
        Put_Line ("========================================");
    end if;

    if VM_ID > Total_VMs then
        delay 5.0;
        return;
    end if;

    pid := fork;
    if pid < 0 then
        Put_Line ("ERRO: fork falhou");
        return;
    end if;

    declare
    -- Instanciações genéricas
    package Net_NIC_Pkg is new relib.nic (Engine => relib.engine.NetEngine.NetEngine);
    package Net_Proto_Pkg is new relib.protocol (nic => Net_NIC_Pkg);
    package Net_Comm_Pkg is new relib.communicator (Protocol => Net_Proto_Pkg);

    package IPC_Pkg is new relib.engine.IPCEngine (N_Proc => Interfaces.C.int (N_IPC));
    package IPC_NIC_Pkg is new relib.nic (Engine => IPC_Pkg.IPCEngine);
    package IPC_Proto_Pkg is new relib.protocol (nic => IPC_NIC_Pkg);
    package IPC_Comm_Pkg is new relib.communicator (Protocol => IPC_Proto_Pkg);

    Net_Comm   : Net_Comm_Pkg.Communicator;
    IPC_Comm   : IPC_Comm_Pkg.Communicator;

    My_Port : constant relib.messages.Address := (Paddr => (others => 0), Port_Num => 0);

    procedure RCU_Loop is
        task Worker_1;
        task body Worker_1 is
            Msg : Storage_Array (0 .. 30);
            From : relib.messages.Address;
        begin
            loop
                if Net_Comm.Receive (Msg, From) then
                    if Integer (Msg (Off_Src)) = VM_ID then
                        if Integer (Msg (Off_Dst)) /= VM_ID then
                            if Net_Comm.Send (Msg) then null; end if;
                        end if;
                    else
                        if Integer (Msg (Off_Dst)) = VM_ID or else Integer (Msg (Off_Dst)) = Broadcast_VM_Net then
                            if IPC_Comm.Send (Msg) then null; end if;
                        end if;
                    end if;
                end if;
            end loop;
        end Worker_1;

        task Worker_2;
        task body Worker_2 is
            Msg : Storage_Array (0 .. 30);
            From : relib.messages.Address;
        begin
            loop
                if IPC_Comm.Receive (Msg, From) then
                    if Integer (Msg (Off_Src)) = VM_ID then
                        if Integer (Msg (Off_Dst)) /= VM_ID then
                            if Net_Comm.Send (Msg) then null; end if;
                        end if;
                    else
                        if Integer (Msg (Off_Dst)) = VM_ID or else Integer (Msg (Off_Dst)) = Broadcast_VM_Net then
                            if IPC_Comm.Send (Msg) then null; end if;
                        end if;
                    end if;
                end if;
            end loop;
        end Worker_2;

    begin
        Put_Line ("RCU (VM" & Integer'Image (VM_ID) & ") inicializada e roteando...");
        delay 15.0;
        Put_Line ("RCU (VM" & Integer'Image (VM_ID) & ") encerrando...");
    end RCU_Loop;

    procedure Sensor_Loop is
        Msg : Storage_Array (0 .. 30);
        From : relib.messages.Address;
        Acks_Received : Natural := 0;
    begin
        Put_Line ("Sensor (VM" & Integer'Image (VM_ID) & ") inicializado.");
        if VM_ID = 1 then
            delay 3.0; -- Espera as RCUs de todas as VMs estabilizarem

            Put_Line ("Sensor VM 1: Enviando Broadcast Data (50 pings)...");
            for I in 1 .. 50 loop
                Msg := (others => 0);
                Msg (Off_Kind) := Kind_Data;
                Msg (Off_Src)  := Storage_Element (VM_ID);
                Msg (Off_Dst)  := Storage_Element (Broadcast_VM_Net);

                Acks_Received := 0;
                T_Start := Clock;
                if IPC_Comm.Send (Msg) then
                    null;
                end if;

                -- Espera o ACK de todas as outras VMs
                loop
                    if IPC_Comm.Receive (Msg, From) then
                        if Msg (Off_Kind) = Kind_Ack and then Integer (Msg (Off_Dst)) = VM_ID then
                            T_End := Clock;
                            RTT_Us := Integer (To_Duration (T_End - T_Start) * 1_000_000.0);
                            Acks_Received := Acks_Received + 1;
                            Put_Line ("[DEBUG_BCASTALL] ::" & Integer'Image (RTT_Us));
                            if Acks_Received = Total_VMs - 1 then
                                exit;
                            end if;
                        end if;
                    end if;
                end loop;
                delay 0.05;
            end loop;

            delay 2.0;

        else
            for I in 1 .. 50 loop
                -- Espera Data e responde Ack para VM 1
                loop
                    if IPC_Comm.Receive (Msg, From) then
                        if Msg (Off_Kind) = Kind_Data and then Integer (Msg (Off_Dst)) = Broadcast_VM_Net then
                            -- Ignora broadcasts do proprio processo
                            if Integer (Msg (Off_Src)) /= VM_ID then
                                Msg (Off_Kind) := Kind_Ack;
                                Msg (Off_Dst)  := Msg (Off_Src);
                                Msg (Off_Src)  := Storage_Element (VM_ID);
                                if IPC_Comm.Send (Msg) then
                                    null;
                                end if;
                                exit;
                            end if;
                        end if;
                    end if;
                end loop;
            end loop;

            delay 2.0;
        end if;

        Put_Line ("[V] Teste concluido na VM" & Integer'Image (VM_ID));
    end Sensor_Loop;
    begin
    if pid > 0 then
        -- PROCESSO PAI: RCU
        Net_Comm.Init (Addr => My_Port);
        IPC_Comm.Init (Addr => My_Port);
        RCU_Loop;
    else
        -- PROCESSO FILHO: SENSOR
        IPC_Comm.Init (Addr => My_Port);
        Sensor_Loop;
    end if;

    end;
end Main;
