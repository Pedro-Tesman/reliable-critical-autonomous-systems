with Ada.Text_IO; use Ada.Text_IO;
with obslib;
with obslib.observer;
with obslib.observed;
with relib.protocol; use relib.protocol;

procedure main is
	type Buffer_Access is access all Integer;
	type Protocol_Number is (P_ARP, P_IP);

	package My_Obslib is new obslib (D => Buffer_Access, C => Protocol_Number);
	package My_Observer is new My_Obslib.Observer;
	package My_Observed is new My_Obslib.Observed (Observer_Pkg => My_Observer);
	use My_Observer;
	use My_Observed;
begin
	null;
end main;
