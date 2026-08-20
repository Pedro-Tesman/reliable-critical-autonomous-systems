package concurrency is
	protected type Semaphore(N : Positive) is
		entry acquire;
		procedure Release;
		function count return Natural;
	private
		Using : Natural := 0;
		Max : Positive := 0;
	end Semaphore;
end concurrency;