package body obslib.observer is

	protected body Bounded_Queue is

        procedure Push (Item : in D) is
        begin
            if Count = Capacity then
                --  Full: drop the oldest pending notification so the newest
                --  one (the more relevant, we hope) always gets through.
                Free_Data (Buf (Head));
                Head := Head mod Capacity + 1;
                Count := Count - 1;
            end if;

            Buf (Tail) := Item;
            Tail := Tail mod Capacity + 1;
            Count := Count + 1;
        end Push;

      entry Pop (Item : out D) when Count > 0 is
		begin
			Item := Buf (Head);
			Head := Head mod Capacity + 1;
			Count := Count - 1;
		end Pop;

   end Bounded_Queue;

	overriding procedure Update
     (Self      : in out Concurrent_Observer;
      Condition : in     C;
      Data      : in     D)
   is
		pragma Unreferenced (Condition);
	begin
		Self.Queue.Push (Data);
	end Update;

	function Updated (Self : in out Concurrent_Observer) return D is
		Result : D;
	begin
		Self.Queue.Pop (Result);
		return Result;
	end Updated;

end obslib.observer;
