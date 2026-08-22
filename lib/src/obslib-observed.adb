package body obslib.observed is

   ------------------------------------------------------------------
   --  Conditionally_Data_Observed
   ------------------------------------------------------------------

   procedure Attach
     (Self      : in out Conditionally_Data_Observed;
      Obs       : Conditional_Data_Observer_Access;
      Condition : in C)
   is
   begin
      for I in Self.Observers'Range loop
         if not Self.Observers (I).Used then
            Self.Observers (I) := (Obs => Obs, Cond => Condition, Used => True);
            Self.Count := Self.Count + 1;
            return;
         end if;
      end loop;
      raise Program_Error with
        "Conditionally_Data_Observed: no free slot (raise Max_Observers)";
   end Attach;

   procedure Detach
     (Self      : in out Conditionally_Data_Observed;
      Obs       : Conditional_Data_Observer_Access;
      Condition : in C)
   is
   begin
      for I in Self.Observers'Range loop
         if Self.Observers (I).Used
           and then Self.Observers (I).Obs = Obs
           and then Self.Observers (I).Cond = Condition
         then
            Self.Observers (I).Used := False;
            Self.Count := Self.Count - 1;
            return;
         end if;
      end loop;
   end Detach;

   function Notify
     (Self      : in out Conditionally_Data_Observed;
      Condition : in     C;
      Data      : in     D) return Boolean
   is
      Notified : Boolean := False;
   begin
      for I in Self.Observers'Range loop
         if Self.Observers (I).Used
           and then Self.Observers (I).Cond = Condition
         then
            Self.Observers (I).Obs.Update (Condition, Data);
            Notified := True;
         end if;
      end loop;
      return Notified;
   end Notify;

   ------------------------------------------------------------------
   --  Concurrent_Observed
   ------------------------------------------------------------------

   procedure Attach
     (Self      : in out Concurrent_Observed;
      Obs       : Concurrent_Observer_Access;
      Condition : in C)
   is
   begin
      for I in Self.Observers'Range loop
         if not Self.Observers (I).Used then
            Self.Observers (I) := (Obs => Obs, Cond => Condition, Used => True);
            Self.Count := Self.Count + 1;
            return;
         end if;
      end loop;
      raise Program_Error with
        "Concurrent_Observed: no free slot (raise Max_Observers)";
   end Attach;

   procedure Detach
     (Self      : in out Concurrent_Observed;
      Obs       : Concurrent_Observer_Access;
      Condition : in C)
   is
   begin
      for I in Self.Observers'Range loop
         if Self.Observers (I).Used
           and then Self.Observers (I).Obs = Obs
           and then Self.Observers (I).Cond = Condition
         then
            Self.Observers (I).Used := False;
            Self.Count := Self.Count - 1;
            return;
         end if;
      end loop;
   end Detach;

   function Notify
     (Self      : in out Concurrent_Observed;
      Condition : in     C;
      Data      : in     D) return Boolean
   is
      Notified : Boolean := False;
   begin
      for I in Self.Observers'Range loop
         if Self.Observers (I).Used
           and then Self.Observers (I).Cond = Condition
         then
            Self.Observers (I).Obs.Update (Condition, Data);
            Notified := True;
         end if;
      end loop;
      return Notified;
   end Notify;

end obslib.observed;
