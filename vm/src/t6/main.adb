-- Cross VM

with Ada.Text_IO;             use Ada.Text_IO;
with Ada.Real_Time;           use Ada.Real_Time;
with Ada.Environment_Variables;
with Interfaces.C;            use Interfaces.C;
with System.Storage_Elements; use System.Storage_Elements;

with relib.communicator;
with relib.message;
with relib.protocol;
with relib.engine.NetEngine;
with relib.engine.IPCEngine;

procedure Main is

    function fork return int;
    pragma Import (C, fork, "fork");

    Total_VMs : constant := 2; -- only VM 1 and 2 participate

    -- Identificadores IPC
    N_IPC     : constant := 2; -- RCU and Sensor

    -- Identificadores da Rede
    Target_VM_Net : constant := 2;

    -- tipos de mensagem
    Kind_Data : constant Storage_Element := 1;
    Kind_Ack  : constant Storage_Element := 2;

    -- Offsets no payload:
    Off_Kind : constant Storage_Offset := 0;
    Off_Src  : constant Storage_Offset := 1;
    Off_Dst  : constant Storage_Offset := 2;

    -- Variáveis
    Net_Comm   : aliased relib.communicator.Communicator;
    IPC_Comm   : aliased relib.communicator.Communicator;
    My_Net_Eng : aliased relib.engine.NetEngine.NetEngine;
    My_IPC_Eng : aliased relib.engine.IPCEngine.IPCEngine;

    My_Port : constant relib.protocol.Address := (Paddr => (others => 0), Port_Num => 0);

    VM_ID : Integer := 1;

    T_Start, T_End : Time;
    RTT_Us         : Integer;

    pid : int;

    procedure RCU_Loop is
        task Worker_1;
        task body Worker_1 is
            Msg : relib.message.Message;
            From : relib.protocol.Address;
        begin
            loop
                if Net_Comm.Receive (Msg, From) then
                    if Integer (Msg.Data (Off_Src)) = VM_ID then
                        if Integer (Msg.Data (Off_Dst)) /= VM_ID then
                            if Net_Comm.Send (Msg) then null; end if;
                        end if;
                    else
                        if Integer (Msg.Data (Off_Dst)) = VM_ID then
                            if IPC_Comm.Send (Msg) then null; end if;
                        end if;
                    end if;
                end if;
            end loop;
        end Worker_1;

        task Worker_2;
        task body Worker_2 is
            Msg : relib.message.Message;
            From : relib.protocol.Address;
        begin
            loop
                if IPC_Comm.Receive (Msg, From) then
                    if Integer (Msg.Data (Off_Src)) = VM_ID then
                        if Integer (Msg.Data (Off_Dst)) /= VM_ID then
                            if Net_Comm.Send (Msg) then null; end if;
                        end if;
                    else
                        if Integer (Msg.Data (Off_Dst)) = VM_ID then
                            if IPC_Comm.Send (Msg) then null; end if;
                        end if;
                    end if;
                end if;
            end loop;
        end Worker_2;

    begin
        Put_Line ("RCU (VM" & Integer'Image (VM_ID) & ") inicializada e roteando...");
        delay 10.0;
        Put_Line ("RCU (VM" & Integer'Image (VM_ID) & ") encerrando...");
    end RCU_Loop;

    procedure Sensor_Loop is
        Msg : relib.message.Message;
        From : relib.protocol.Address;
    begin
        Put_Line ("Sensor (VM" & Integer'Image (VM_ID) & ") inicializado.");
        if VM_ID = 1 then
            delay 2.0; -- Espera a RCU de ambas as VMs estabilizarem

            Put_Line ("Sensor VM 1: Enviando Kind_Data para VM 2 (50 pings)...");
            for I in 1 .. 50 loop
                Msg.Data := (others => 0);
                Msg.Data (Off_Kind) := Kind_Data;
                Msg.Data (Off_Src)  := Storage_Element (VM_ID);
                Msg.Data (Off_Dst)  := Storage_Element (Target_VM_Net);

                T_Start := Clock;
                if IPC_Comm.Send (Msg) then
                    null;
                end if;

                -- Espera o ACK
                loop
                    if IPC_Comm.Receive (Msg, From) then
                        if Msg.Data (Off_Kind) = Kind_Ack and then Integer (Msg.Data (Off_Dst)) = VM_ID then
                            T_End := Clock;
                            RTT_Us := Integer (To_Duration (T_End - T_Start) * 1_000_000.0);
                            Put_Line ("[DEBUG_CROSSVM] ::" & Integer'Image (RTT_Us));
                            exit;
                        end if;
                    end if;
                end loop;
                delay 0.05;
            end loop;
            
            delay 2.0;

        elsif VM_ID = 2 then
            for I in 1 .. 50 loop
                -- Espera Data e responde Ack
                loop
                    if IPC_Comm.Receive (Msg, From) then
                        if Msg.Data (Off_Kind) = Kind_Data and then Integer (Msg.Data (Off_Dst)) = VM_ID then
                            Msg.Data (Off_Kind) := Kind_Ack;
                            Msg.Data (Off_Dst)  := Msg.Data (Off_Src);
                            Msg.Data (Off_Src)  := Storage_Element (VM_ID);
                            if IPC_Comm.Send (Msg) then
                                null;
                            end if;
                            exit;
                        end if;
                    end if;
                end loop;
            end loop;
            
            delay 2.0;
        end if;
        
        Put_Line ("[V] Teste concluido na VM" & Integer'Image (VM_ID));
    end Sensor_Loop;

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
        Put_Line ("===  TEST 6 (Cross-VM RCU Bridge)    ===");
        Put_Line ("========================================");
    end if;

    if VM_ID > Total_VMs then
        delay 5.0;
        return;
    end if;

    My_IPC_Eng.nproc := int (N_IPC);

    pid := fork;
    if pid < 0 then
        Put_Line ("ERRO: fork falhou");
        return;
    end if;

    if pid > 0 then
        -- PROCESSO PAI: RCU
        Net_Comm.Init (Addr => My_Port, Eng => My_Net_Eng'Unchecked_Access);
        IPC_Comm.Init (Addr => My_Port, Eng => My_IPC_Eng'Unchecked_Access);
        RCU_Loop;
    else
        -- PROCESSO FILHO: SENSOR
        IPC_Comm.Init (Addr => My_Port, Eng => My_IPC_Eng'Unchecked_Access);
        Sensor_Loop;
    end if;

end Main;
