------------------------------------------------------------------------------
--  Entrega 2 -- teste de comunicacao entre processos de um mesmo sistema
--  autonomo, exercitando a pilha inteira (Communicator -> Protocol -> NIC ->
--  IPCEngine -> memoria compartilhada).
--
--      p_i  --PING (broadcast)-->  todos
--      p_j  --PONG (broadcast, endereçado a p_i no payload)-->  p_i
--
--  Cada processo termina depois de ver os N-1 PINGs, os N-1 PONGs que lhe
--  pertencem e os N-1 DONEs.
--
--  NAO HA NENHUM SLEEP/DELAY AQUI.  A sincronizacao e toda bloqueante:
--    * o rendezvous inicial esta dentro de IPCEngine.open (o msgrcv dos N-1
--      anuncios so retorna quando todos os processos subiram), e os
--      observadores sao registrados antes dele, entao nenhum frame chega a uma
--      tabela de observadores vazia;
--    * Communicator.Receive bloqueia na entry da Bounded_Queue, alimentada
--      pela task de recepcao da NIC, que por sua vez bloqueia em epoll_wait.
------------------------------------------------------------------------------

with Ada.Text_IO; use Ada.Text_IO;
with Ada.Real_Time; use Ada.Real_Time;
with Interfaces.C; use Interfaces.C;
with System.Storage_Elements; use System.Storage_Elements;

with relib.engine.IPCEngine;
with relib.communicator;
with relib.protocol;
with relib.message;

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

    Comm  : relib.communicator.Communicator;
    My_Engine : aliased relib.engine.IPCEngine.IPCEngine;
    My_Id : Natural := 1;

    function Img (V : Integer) return String is
        S : constant String := Integer'Image (V);
    begin
        if S (S'First) = ' ' then
            return S (S'First + 1 .. S'Last);
        end if;
        return S;
    end Img;

    function Tag return String is ("[p" & Img (My_Id) & "] ");

    procedure Emit (Kind : Storage_Element; To : Natural) is
        Msg : relib.message.Message;
        Ok  : Boolean;
    begin
        Msg.data := (others => 0);
        Msg.data (Off_Kind) := Kind;
        Msg.data (Off_From) := Storage_Element (My_Id);
        Msg.data (Off_To)   := Storage_Element (To);
        Ok := Comm.Send (Msg);
        if not Ok then
            Put_Line (Tag & "ERRO: Send falhou");
        end if;
    end Emit;

    pid  : int;
    Msg  : relib.message.Message;
    From : relib.protocol.Address;

    Pings     : Natural := 0;
    Pongs     : Natural := 0;
    Dones     : Natural := 0;
    Done_Sent : Boolean := False;

    T_Start : Time;
    T_End   : Time;
    RTT_Us  : Integer;
begin
    --  Nada de Put_Line antes do fork: o buffer do Text_IO seria duplicado
    --  nos filhos.  Tambem nao existe nenhuma task ainda, o que torna o fork
    --  seguro -- a primeira (Receive_Data_Task) so nasce no Init abaixo.
    for I in 2 .. N loop
        pid := fork;
        if pid < 0 then
            Put_Line ("ERRO: fork falhou");
            return;
        end if;
        if pid = 0 then
            My_Id := I;     --  filho: assume a identidade I e nao se replica
            exit;
        end if;
    end loop;

    My_Engine.nproc := int (N);

    Comm.Init ((Paddr    => (others => 0),
                Port_Num => 0),
               My_Engine'Unchecked_Access);

    Put_Line (Tag & "no ar: pid=" & Img (Integer (getpid)));

    T_Start := Clock;
    Emit (Kind_Ping, 0);

    loop
        if Comm.Receive (Msg, From) then
            declare
                Kind : constant Storage_Element := Msg.data (Off_Kind);
                Src  : constant Natural := Natural (Msg.data (Off_From));
                Dst  : constant Natural := Natural (Msg.data (Off_To));
            begin
                if Src /= My_Id then
                    case Kind is
                        when Kind_Ping =>
                            Pings := Pings + 1;
                            Put_Line (Tag & "PING de p" & Img (Src)
                                      & " -> respondendo PONG");
                            Emit (Kind_Pong, Src);

                        when Kind_Pong =>
                            if Dst = My_Id then
                                T_End := Clock;
                                RTT_Us := Integer (To_Duration (T_End - T_Start) * 1_000_000.0);
                                Pongs := Pongs + 1;
                                Put_Line (Tag & "PONG de p" & Img (Src));
                                Put_Line ("[DEBUG_IPCPING] ::" & Integer'Image (RTT_Us));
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
            Emit (Kind_Done, 0);
        end if;

        exit when Done_Sent and then Dones = N - 1;
    end loop;

    Put_Line (Tag & "OK: pings=" & Img (Pings) & " pongs=" & Img (Pongs)
              & " dones=" & Img (Dones));

    Comm.Close;
end main;
