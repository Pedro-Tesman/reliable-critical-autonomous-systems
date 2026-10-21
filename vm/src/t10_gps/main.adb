with Ada.Text_IO;             use Ada.Text_IO;
with Ada.Environment_Variables;
with Interfaces.C;            use Interfaces.C;
with System.Storage_Elements; use System.Storage_Elements;
with RawSockets;              use RawSockets;

with relib.engine.NetEngine;
with relib.communicator;
with relib.protocol;
with relib.nic;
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

    type Position is record
        Lat : Integer;
        Lon : Integer;
    end record;

    --  tipos de mensagem do teste
    Kind_Ping : constant Storage_Element := 1;
    Kind_Pong : constant Storage_Element := 2;

    --  payload: [0] = tipo, [1] = quem enviou, [2] = destinatario (0 = todos)
    Off_Kind : constant Storage_Offset := 0;
    Off_From : constant Storage_Offset := 1;
    Off_To   : constant Storage_Offset := 2;

    Dest_All : constant Storage_Element := 0;

    VM_ID : constant Integer := Get_VM_ID;

    function Kind_Name (K : Storage_Element) return String is
    begin
        case K is
            when Kind_Ping => return "PING";
            when Kind_Pong => return "PONG";
            when others    => return "";
        end case;
    end Kind_Name;

    function Target_Name (T : Storage_Element) return String is
    begin
        if T = Dest_All then
            return "ALL";
        else
            return "VM" & T'Image;
        end if;
    end Target_Name;
begin
    Put_Line ("VM_ID = " & VM_ID'Image);

    declare
        Fd       : int;
        Path     : constant char_array := To_C ("/dev/gps");
        LocalPos : Position;
        N        : unsigned_short;
        pragma Unreferenced (N);

        package Net_NIC_Pkg is new relib.nic (Engine => relib.engine.NetEngine.NetEngine);
        package Net_Proto_Pkg is new relib.protocol (nic => Net_NIC_Pkg);
        package Net_Comm_Pkg is new relib.communicator (Protocol => Net_Proto_Pkg);

        Comm : Net_Comm_Pkg.Communicator;

        My_Port : constant relib.messages.Address := (Paddr => (others => 0), Port_Num => 0);

        Tx_Msg  : Storage_Array (0 .. 31) := (others => 0);
        Rx_Msg  : Storage_Array (0 .. 31);
        From    : relib.messages.Address;
        TS      : relib.messages.Timestamp;
        FromPos : relib.messages.Position;
        Ok      : Boolean;

        procedure send_msg (Tx_Kind : in Storage_Element; Tx_To : in Storage_Element) is
        begin
            Tx_Msg := (others => 0);
            Tx_Msg (Off_Kind) := Tx_Kind;
            Tx_Msg (Off_From) := Storage_Element (VM_ID);
            Tx_Msg (Off_To)   := Tx_To;

            Ok := Comm.Send (Tx_Msg);
            if not Ok then
                Put_Line ("Falha ao enviar mensagem");
            end if;

            Put_Line ("[VM " & VM_ID'Image & "] :: enviei " & Kind_Name (Tx_Kind) & " para " & Target_Name (Tx_To) &
                      " de (" &LocalPos.Lat'Image & ", " & LocalPos.Lon'Image & ")");
        end send_msg;

        procedure receive_msg is
            Rx_Kind : Storage_Element;
            Rx_From : Storage_Element;
            Rx_To   : Storage_Element;
        begin
            if Comm.Receive (Rx_Msg, From, TS, FromPos) then
                Rx_Kind := Rx_Msg (Off_Kind);
                Rx_From := Rx_Msg (Off_From);
                Rx_To   := Rx_Msg (Off_To);

                if Rx_From /= Storage_Element (VM_ID) then
                    Put_Line ("[VM " & VM_ID'Image & "] :: recebi " & Kind_Name (Rx_Kind) & " da VM " & Target_Name (Rx_From) &
                              " de (" &FromPos.x'Image & ", " & FromPos.y'Image & ")");

                    if Rx_Kind = Kind_Ping and then (Rx_To = Dest_All or Rx_To = Storage_Element (VM_ID)) then
                        send_msg (Kind_Pong, Rx_From);
                    end if;
                end if;
            end if;
        end receive_msg;
    begin
        Comm.Init (Addr => My_Port, use_geo => True);

        Fd := Open (Path, 0, 0);
        if Fd = -1 then
            Put_Line ("Falha ao abrir /dev/gps. Mantendo daemon vivo...");
            loop
                delay 10.0;
            end loop;
        else
            loop
                N := Read (Fd, LocalPos'Address, 8);
                Put_Line ("[GPS] :: Lat: " & LocalPos.Lat'Image & " | Lon: " & LocalPos.Lon'Image);

                send_msg (Kind_Ping, Dest_All);
                receive_msg;

                delay 1.0;
            end loop;
        end if;
    end;

end Main;
