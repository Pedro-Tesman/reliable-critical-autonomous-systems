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

    type Position is record
        Lat : Integer;
        Lon : Integer;
    end record;

    VM_ID : constant Integer := Get_VM_ID;

begin
    Put_Line ("VM_ID = " & VM_ID'Image);

    declare
        Fd   : int;
        Path : constant char_array := To_C ("/dev/gps");
        Pos  : Position;
        N    : unsigned_short;
        pragma Unreferenced (N);
    begin
        Fd := Open (Path, 0, 0);
        if Fd = -1 then
            Put_Line ("Falha ao abrir /dev/gps. Mantendo daemon vivo...");
            loop
                delay 10.0;
            end loop;
        else
            loop
                N := Read (Fd, Pos'Address, 8);
                Put_Line ("Lat: " & Pos.Lat'Image);
                Put_Line ("Lon: " & Pos.Lon'Image);

                delay 0.5;
            end loop;
        end if;
    end;

end Main;
