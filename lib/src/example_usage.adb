with Ada.Text_IO; use Ada.Text_IO;
with obslib;
with obslib.observer;
with obslib.observed;

procedure Test_Main is

   type Buffer_Access is access all Integer;
   type Protocol_Number is (P_ARP, P_IP);

   package My_Obslib is new obslib (D => Buffer_Access, C => Protocol_Number);
   package My_Observer is new My_Obslib.Observer;
   package My_Observed is new My_Obslib.Observed (Observer_Pkg => My_Observer);
   use My_Observer;
   use My_Observed;

   Obs1 : aliased My_Observer.Concurrent_Observer (Capacity => 4);
   Chan : My_Observed.Concurrent_Observed (Max_Observers => 2);

   task type Producer_T;
   task type Consumer_T;

   task body Producer_T is
   begin
      for I in 1 .. 5 loop
         declare
            V : constant Buffer_Access := new Integer'(I);
            Notified : Boolean;
         begin
            Notified := Chan.Notify (P_IP, V);
            Put_Line ("produced " & Integer'Image (I) &
                      " notified=" & Boolean'Image (Notified));
         end;
         delay 0.01;
      end loop;
   end Producer_T;

   task body Consumer_T is
   begin
      for I in 1 .. 5 loop
         declare
            V : constant Buffer_Access := Obs1.Updated;
         begin
            Put_Line ("consumed " & Integer'Image (V.all));
         end;
      end loop;
   end Consumer_T;

begin
   Chan.Attach (Obs1'Access, P_IP);
   declare
      P : Producer_T;
      Cn : Consumer_T;
   begin
      null;
   end;
end Test_Main;
