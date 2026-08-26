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

    N_Pings : constant := 20;

    Comm        : relib.communicator.Communicator;
    My_Port     : constant relib.protocol.Address :=
                    (Paddr => (others => 0), Port_Num => 0);
    Sender_Port : relib.protocol.Address;

    Tx_Msg : relib.message.Message;
    Rx_Msg : relib.message.Message;

    Test_String : constant String := "Ping - RELib Etapa 1";
    Ok          : Boolean;

    T_Start : Time;
    T_End   : Time;
    RTT_Us  : Integer;

    Stats  : relib.ethernet.Statistics_Snapshot;
    VM_ID  : Integer := 0;

begin
    -- Read VM ID exported by /init from so2.vm_id= kernel argument
    declare
        S : constant String :=
              Ada.Environment_Variables.Value ("SO2_VM_ID", "0");
    begin
        VM_ID := Integer'Value (S);
    exception
        when others => VM_ID := 0;
    end;

    Put_Line ("--- RELib Init | VM_ID =" & Integer'Image (VM_ID) & " ---");

    Comm.Init (Addr => My_Port);

    -- Mount the message payload once
    for I in Test_String'Range loop
        Tx_Msg.Data (Storage_Offset (I - Test_String'First)) :=
            Storage_Element (Character'Pos (Test_String (I)));
    end loop;

    if VM_ID = 1 then
        -- CLIENT (VM 1): send pings and measure RTT
        Put_Line ("[CLIENT] Waiting 5 seconds for network and server to be ready...");
        delay 5.0;
        Put_Line ("[CLIENT] Sending" & Integer'Image (N_Pings) & " pings...");

        for Iteration in 1 .. N_Pings loop
            T_Start := Clock;
            Ok := Comm.Send (Tx_Msg);

            if not Ok then
                Put_Line ("[-] Send failed on iteration" & Integer'Image (Iteration));
                exit;
            end if;

            Ok := Comm.Receive (Rx_Msg, Sender_Port);
            T_End := Clock;

            if Ok then
                RTT_Us := Integer (To_Duration (T_End - T_Start) * 1_000_000.0);
                Put_Line ("[DEBUG] ::" & Integer'Image (RTT_Us));
            else
                Put_Line ("[-] Receive failed on iteration" & Integer'Image (Iteration));
            end if;
        end loop;

        Put_Line ("[V] Client done.");

    elsif VM_ID = 2 then
        -- SERVER (VM 2): receive pings and echo them back
        Put_Line ("[SERVER] Echo server ready, waiting for"
                  & Integer'Image (N_Pings) & " pings...");

        for Iteration in 1 .. N_Pings loop
            Ok := Comm.Receive (Rx_Msg, Sender_Port);

            if Ok then
                Put_Line ("[<] Echo #" & Integer'Image (Iteration));
                Ok := Comm.Send (Rx_Msg);
                if not Ok then
                    Put_Line ("[-] Echo send failed on iteration"
                              & Integer'Image (Iteration));
                end if;
            else
                Put_Line ("[-] Server receive failed on iteration"
                          & Integer'Image (Iteration));
            end if;
        end loop;

        Put_Line ("[V] Server done.");

    else
        -- IDLE (VMs 3, 4, 5): not involved in this test
        Put_Line ("[IDLE] VM_ID =" & Integer'Image (VM_ID)
                  & " has no role in this test. Exiting.");
    end if;

    -- nic stats
    Stats := Comm.Statistics;
    New_Line;
    Put_Line ("=== NIC Statistics ===");
    Put_Line ("  Tx Packets : " & Unsigned_64'Image (Stats.Tx_Packets));
    Put_Line ("  Tx Bytes   : " & Unsigned_64'Image (Stats.Tx_Bytes));
    Put_Line ("  Rx Packets : " & Unsigned_64'Image (Stats.Rx_Packets));
    Put_Line ("  Rx Bytes   : " & Unsigned_64'Image (Stats.Rx_Bytes));
    Put_Line ("======================");

    Comm.Close;
    Put_Line ("--- Done ---");

end Main;
