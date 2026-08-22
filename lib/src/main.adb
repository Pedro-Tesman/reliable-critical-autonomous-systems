with Ada.Text_IO;
with relib.engine; use relib.engine;
with System.Storage_Elements;

procedure main is
	E : Engine;
	st: System.Storage_Elements.Storage_Array(0..20);
	mc: MAC;
	v : Boolean;
begin
	E.open;
	v := E.recv(from => mc, data => st);
	for I in st'Range loop
		Ada.Text_IO.Put (Integer'Image (Integer (st (I))));
		Ada.Text_IO.Put (" ");
	end loop;
Ada.Text_IO.New_Line;
end main;
