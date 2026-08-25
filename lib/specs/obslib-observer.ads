-- with concurrency; use concurrency; -- nao é usado

generic
package obslib.observer is

   --------------------------------------------------------------------
   --  Conditional_Data_Observer
   --------------------------------------------------------------------
   --  Synchronous observer. Update is invoked directly, in the caller's
   --  own context, by whoever calls the matching Observed's Notify --
   --  typically a POSIX signal handler or a kernel-notification path.
   --  Implementations must not block and must not allocate memory.
   --------------------------------------------------------------------
    type Conditional_Data_Observer is limited interface;

    procedure Update
        (Self      : in out Conditional_Data_Observer;
        Condition : in     C;
        Data      : in     D) is abstract;

    type Conditional_Data_Observer_Access is access all Conditional_Data_Observer'Class;

    --------------------------------------------------------------------
    --  Concurrent_Observer
    --------------------------------------------------------------------
    --  Decouples the Observed from a consumer task through a bounded
    --  queue guarded by a counting semaphore: Update enqueues data and
    --  signals (safe to call from an asynchronous/interrupt context);
    --  Updated blocks the calling task until data is available and then
    --  dequeues it (this is the primitive that gives Communicator.receive
    --  its "assi­ncrona, sem rendezvous" semantics from the caller's own
    --  thread's point of view).
    --
    --  Capacity bounds the number of pending, not-yet-consumed
    --  notifications. If a producer outruns the consumer, Update drops
    --  the oldest pending item to make room, rather than blocking the
    --  (typically asynchronous) producer.
    --------------------------------------------------------------------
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
