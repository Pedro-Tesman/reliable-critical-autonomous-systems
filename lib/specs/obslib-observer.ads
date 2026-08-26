-- with concurrency; use concurrency; -- nao � usado

generic
package obslib.observer is

    type Conditional_Data_Observer is limited interface;

    procedure Update
        (Self      : in out Conditional_Data_Observer;
        Condition : in     C;
        Data      : in     D) is abstract;

    type Conditional_Data_Observer_Access is access all Conditional_Data_Observer'Class;

    type Concurrent_Observer (Capacity : Positive) is
        limited new Conditional_Data_Observer with private;

    overriding procedure Update
        (Self      : in out Concurrent_Observer;
        Condition : in     C;
        Data      : in     D);

    function Updated (Self : in out Concurrent_Observer) return D;
    --  Blocks the calling task until a notification is available, then
    --  returns its data (FIFO order).

    type Concurrent_Observer_Access is access all Concurrent_Observer'Class;

private

	type Data_Array is array (Positive range <>) of D;

	protected type Bounded_Queue (Capacity : Positive) is
      procedure Push (Item : in D);
      entry Pop (Item : out D);
   private
      Buf   : Data_Array (1 .. Capacity);
      Head  : Positive := 1;
      Tail  : Positive := 1;
      Count : Natural  := 0;
   end Bounded_Queue;

	type Concurrent_Observer (Capacity : Positive) is
     limited new Conditional_Data_Observer with record
        Queue : Bounded_Queue (Capacity);
     end record;

end obslib.observer;
