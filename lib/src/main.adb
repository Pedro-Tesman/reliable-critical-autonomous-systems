with Ada.Text_IO;
with relib.engine; use relib.engine;
with System.Storage_Elements; use System.Storage_Elements;

procedure main is
	E : Engine;
	st : Storage_Array (0 .. 63) := (others => 0);
	mc : MAC := (others => 16#FF#);
	v : Boolean;
begin
	E.open;
	v := E.send(mc, st);
end main;
