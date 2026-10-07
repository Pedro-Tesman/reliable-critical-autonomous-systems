with Ada.Text_IO;  use Ada.Text_IO;
with Ada.Environment_Variables;
with Interfaces.C; use Interfaces.C;
with RawSockets;   use RawSockets;
with relib.ptpnode;
with relib.messages;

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

    Node : relib.ptpnode.ptpn;
begin
    if VM_ID = 1 then
        Put_Line ("[INIT] VM 1 atuando como ALFA PTP.");
        Node.Init (Is_Master => True);
    else
        Put_Line
           ("[INIT] VM" & Integer'Image (VM_ID) & " atuando como BETA PTP.");
        Node.Init (Is_Master => False);
    end if;

    -- Executa loop de leitura do /dev/ptp para printar a convergencia
    declare
        FD    : int;
        Path  : constant char_array := To_C ("/dev/ptp");
        Epoch : aliased unsigned_long := 0;
        N     : unsigned_short;
        pragma Unreferenced (N);
    begin
        FD := Open (Path, 2, 2);
        if FD /= -1 then
            loop
                N := Read (FD, Epoch'Address, 8);

                if VM_ID /= 1 then
                    if Node.Check_Syncplease then
                        Put_Line
                           ("[BETA"
                            & Integer'Image (VM_ID)
                            & "] => Disparando SYNCPLEASE (to ALPHA)");
                    end if;

                    Put_Line
                       ("[DEBUG_PTP_DELAY] :: "
                        & relib.messages.Timestamp_Diff'Image
                             (Node.Get_Mean_Delay));
                end if;

                delay 1.0;
            end loop;
        else
            Put_Line ("Falha ao abrir /dev/ptp. Mantendo daemon vivo...");
            loop
                delay 10.0;
            end loop;
        end if;
    end;

end Main;
