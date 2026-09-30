-- IPCPING

with Ada.Text_IO; use Ada.Text_IO;
with Ada.Real_Time; use Ada.Real_Time;
with Interfaces.C; use Interfaces.C;
with System.Storage_Elements; use System.Storage_Elements;

with relib.engine.IPCEngine;
with relib.communicator;
with relib.protocol;
with relib.nic;
with relib.messages;

procedure main is

    function fork return int;
    pragma Import (C, fork, "fork");

    function getpid return int;
    pragma Import (C, getpid, "getpid");

    N : constant := 5;

    --  tipos de mensagem do teste
    Kind_Ping : constant Storage_Element := 1;
    Kind_Pong : constant Storage_Element := 2;
    Kind_Done : constant Storage_Element := 3;

    --  payload: [0] = tipo, [1] = quem enviou, [2] = destinatario (0 = todos)
    Off_Kind : constant Storage_Offset := 0;
    Off_From : constant Storage_Offset := 1;
    Off_To   : constant Storage_Offset := 2;

    -- Instanciação genérica
    package IPC_Pkg is new relib.engine.IPCEngine (N_Proc => Interfaces.C.int (N));
    package IPC_NIC_Pkg is new relib.nic (Engine => IPC_Pkg.IPCEngine);
    package IPC_Proto_Pkg is new relib.protocol (nic => IPC_NIC_Pkg);
    package IPC_Comm_Pkg is new relib.communicator (Protocol => IPC_Proto_Pkg);

    My_Id : Natural := 1;
    pid   : int;

    function Img (V : Integer) return String is
        S : constant String := Integer'Image (V);
    begin
        if S (S'First) = ' ' then
            return S (S'First + 1 .. S'Last);
        end if;
        return S;
    end Img;

    function Tag return String is ("[p" & Img (My_Id) & "] ");

    -- (Comm, Emit, and state variables are declared after fork)
begin
    --  Nada de Put_Line antes do fork: o buffer do Text_IO seria duplicado
    --  nos filhos.  Tambem nao existe nenhuma task ainda, o que torna o fork
    --  seguro -- a primeira (Receive_Data_Task) so nasce no Init abaixo.
    for I in 2 .. N loop
        pid := fork;
        if pid < 0 then
            Put_Line ("ERRO: fork falhou");
            Flush;
            return;
        end if;
        if pid = 0 then
            My_Id := I;     --  filho: assume a identidade I e nao se replica
            Put_Line ("Child " & Img (I) & " started");
            Flush;
            exit;
        end if;
    end loop;

    declare
        Comm  : IPC_Comm_Pkg.Communicator;

        procedure Emit (Kind : Storage_Element; To : Natural; Msg_Buf : in out Storage_Array) is
            Ok  : Boolean;
        begin
            Msg_Buf := (others => 0);
            Msg_Buf (Off_Kind) := Kind;
            Msg_Buf (Off_From) := Storage_Element (My_Id);
            Msg_Buf (Off_To)   := Storage_Element (To);
            Ok := Comm.Send (Msg_Buf);
            if not Ok then
                Put_Line (Tag & "ERRO: Send falhou");
                Flush;
            end if;
        end Emit;

        Msg  : Storage_Array (0 .. 30);
        From : relib.messages.Address;

        Pings     : Natural := 0;
        Pongs     : Natural := 0;
        Dones     : Natural := 0;
        Done_Sent : Boolean := False;

        T_Start : Time;
        T_End   : Time;
        RTT_Us  : Integer;
    begin
        Comm.Init (Addr => (Paddr => (others => 0), Port_Num => 0));

    Put_Line (Tag & "no ar: pid=" & Img (Integer (getpid)));
    Flush;

        T_Start := Clock;
        Emit (Kind_Ping, 0, Msg);

    loop
        if Comm.Receive (Msg, From) then
            declare
                Kind : constant Storage_Element := Msg (Off_Kind);
                Src  : constant Natural := Natural (Msg (Off_From));
                Dst  : constant Natural := Natural (Msg (Off_To));
            begin
                if Src /= My_Id then
                    case Kind is
                        when Kind_Ping =>
                            Pings := Pings + 1;
                            Put_Line (Tag & "PING de p" & Img (Src)
                                      & " -> respondendo PONG");
                            Flush;
                                Emit (Kind_Pong, Src, Msg);

                        when Kind_Pong =>
                            if Dst = My_Id then
                                T_End := Clock;
                                RTT_Us := Integer (To_Duration (T_End - T_Start) * 1_000_000.0);
                                Pongs := Pongs + 1;
                                Put_Line (Tag & "PONG de p" & Img (Src));
                                Put_Line ("[DEBUG_IPCPING] ::" & Integer'Image (RTT_Us));
                                Flush;
                            end if;

                        when Kind_Done =>
                            Dones := Dones + 1;

                        when others =>
                            null;
                    end case;
                end if;
            end;
        end if;

            if not Done_Sent and then Pings = N - 1 and then Pongs = N - 1 then
                Done_Sent := True;
                Emit (Kind_Done, 0, Msg);
            end if;

        exit when Done_Sent and then Dones = N - 1;
    end loop;

        Put_Line (Tag & "OK: pings=" & Img (Pings) & " pongs=" & Img (Pongs)
                  & " dones=" & Img (Dones));
        Flush;

        Comm.Close;
    end;
end main;
