with obslib.observer;

generic
   with package Observer_Pkg is new obslib.observer (<>);
package obslib.observed is

   use Observer_Pkg;

   --------------------------------------------------------------------
   --  Conditionally_Data_Observed
   --------------------------------------------------------------------
   --  Synchronous counterpart of Conditional_Data_Observer: Notify calls
   --  Update directly on every attached observer whose Condition
   --  matches, in the caller's own context. Bounded storage, no
   --  dynamic allocation -> safe to call from a signal handler / kernel
   --  callback. Max_Observers bounds how many observers can attach.
   --------------------------------------------------------------------
   type Conditionally_Data_Observed (Max_Observers : Positive) is tagged private;

   procedure Attach
     (Self      : in out Conditionally_Data_Observed;
      Obs       : Conditional_Data_Observer_Access;
      Condition : in C);

   procedure Detach
     (Self      : in out Conditionally_Data_Observed;
      Obs       : Conditional_Data_Observer_Access;
      Condition : in C);

   function Notify
     (Self      : in out Conditionally_Data_Observed;
      Condition : in     C;
      Data      : in     D) return Boolean;
   --  Returns True if at least one observer was notified.

   --------------------------------------------------------------------
   --  Concurrent_Observed
   --------------------------------------------------------------------
   --  Same bookkeeping, for observers that consume asynchronously
   --  through a Concurrent_Observer (semaphore + queue).
   --------------------------------------------------------------------
   type Concurrent_Observed (Max_Observers : Positive) is tagged private;

   procedure Attach
     (Self      : in out Concurrent_Observed;
      Obs       : Concurrent_Observer_Access;
      Condition : in C);

   procedure Detach
     (Self      : in out Concurrent_Observed;
      Obs       : Concurrent_Observer_Access;
      Condition : in C);

   function Notify
     (Self      : in out Concurrent_Observed;
      Condition : in     C;
      Data      : in     D) return Boolean;

private

   type Cond_Entry is record
      Obs  : Conditional_Data_Observer_Access;
      Cond : C;
      Used : Boolean := False;
   end record;

   type Cond_Table is array (Positive range <>) of Cond_Entry;

   type Conditionally_Data_Observed (Max_Observers : Positive) is tagged record
      Observers : Cond_Table (1 .. Max_Observers);
      Count     : Natural := 0;
   end record;

   type Conc_Entry is record
      Obs  : Concurrent_Observer_Access;
      Cond : C;
      Used : Boolean := False;
   end record;

   type Conc_Table is array (Positive range <>) of Conc_Entry;

   type Concurrent_Observed (Max_Observers : Positive) is tagged record
      Observers : Conc_Table (1 .. Max_Observers);
      Count     : Natural := 0;
   end record;

end obslib.observed;
