with Ada.Text_IO;             use Ada.Text_IO;
with Ada.Environment_Variables;
with Ada.Exceptions;
with System.Storage_Elements; use System.Storage_Elements;
with Ada.Unchecked_Conversion;

with relib.messages;

with PTP_Messages; use PTP_Messages;
with PTP_FSM;      use PTP_FSM;

procedure Main is
    function Get_VM_ID return Integer is
        S : constant String :=
           Ada.Environment_Variables.Value ("SO2_VM_ID", "1");
    begin
        return Integer'Value (S);
    exception
        when others =>
            return 1;
    end Get_VM_ID;

    VM_ID : constant Integer := Get_VM_ID;

    -- Unchecked conversions para o Receiver
    function Array_To_Sync is new
       Ada.Unchecked_Conversion (Storage_Array, Sync_Msg);
    function Array_To_FUp is new
       Ada.Unchecked_Conversion (Storage_Array, Follow_Up_Msg);
    function Array_To_DReq is new
       Ada.Unchecked_Conversion (Storage_Array, Delay_Req_Msg);
    function Array_To_DResp is new
       Ada.Unchecked_Conversion (Storage_Array, Delay_Resp_Msg);
    function Array_To_Sp is new
       Ada.Unchecked_Conversion (Storage_Array, Syncplease_Msg);

    -- Instancia do Comunicador
    Comm    : aliased PTP_FSM.Net_Communicator.Communicator;
    My_Addr : relib.messages.Address;

    -- Instancias da FSM (objetos protegidos)
    Master : aliased PTP_FSM.Master_Node;
    Slave  : aliased PTP_FSM.Slave_Node;

    task Receiver;
    task body Receiver is
        Msg_Array : Storage_Array (1 .. 64); -- Fix MTU limit
        From      : relib.messages.Address;
        Msg_Type  : PTP_Messages.Msg_Type;
    begin
        Put_Line
           ("[Receiver] Iniciando task de recepcao na VM"
            & Integer'Image (VM_ID));
        loop
            if Comm.Receive (Msg_Array, From) then
                Msg_Type := Get_Msg_Type (Msg_Array);

                if VM_ID = 1 then
                    Put_Line ("[Receiver VM 1] Recebeu MSG = " & Msg_Type'Image);
                    -- Logica do Mestre
                    if Msg_Type = SYNCPLEASE then
                        Master.On_Syncplease (Array_To_Sp (Msg_Array), From);
                    elsif Msg_Type = DELAY_REQ then
                        -- T4 timestamp mockado na recepcao
                        Master.On_Delay_Req
                           (Array_To_DReq (Msg_Array), 123456789);
                    end if;
                else
                    Put_Line ("[Receiver VM" & Integer'Image(VM_ID) & "] Recebeu MSG = " & Msg_Type'Image);
                    -- Logica do Escravo
                    if Msg_Type = SYNC then
                        -- T2 timestamp mockado na recepcao
                        Slave.On_Sync (Array_To_Sync (Msg_Array), 123456789);
                    elsif Msg_Type = FOLLOW_UP then
                        Slave.On_Follow_Up (Array_To_FUp (Msg_Array));
                    elsif Msg_Type = DELAY_RESP then
                        Slave.On_Delay_Resp (Array_To_DResp (Msg_Array));
                    end if;
                end if;
            end if;
            delay 0.001; -- Previne busy waiting extremo
        end loop;
    end Receiver;

    task Timer;
    task body Timer is
    begin
        if VM_ID > 1 then
            Put_Line
               ("[Timer] Iniciando timer de slave na VM"
                & Integer'Image (VM_ID));
            loop
                begin
                    Slave.On_Timer_Tick;
                exception
                    when E : others =>
                        Ada.Text_IO.Put_Line ("[Timer] EXCEPTION: " & Ada.Exceptions.Exception_Information(E));
                end;
                delay 0.1; -- 100ms tick para a FSM do Escravo
            end loop;
        end if;
    end Timer;

begin
    My_Addr.Paddr := (others => 0);
    My_Addr.Paddr (5) := System.Storage_Elements.Storage_Element (VM_ID);
    My_Addr.Port_Num := 1234;

    -- 2. Inicializa Comunicador
    Comm.Init (Addr => My_Addr);

    -- 3. Inicializa FSM
    if VM_ID = 1 then
        Put_Line ("[INIT] VM 1 atuando como MESTRE PTP.");
        Master.Set_Communicator (Comm'Unchecked_Access);
    else
        Put_Line
           ("[INIT] VM"
            & Integer'Image (VM_ID)
            & " atuando como ESCRAVO PTP.");
        Slave.Set_Communicator (Comm'Unchecked_Access, My_Addr);
        Slave.Set_Interval
           (1000); -- Intervalo (em ms) definido em tese via drift test
    end if;

    -- 4. O loop principal apenas mantem a thread do processo viva enquanto as Tasks rodam.
    loop
        delay 10.0;
    end loop;
end Main;
