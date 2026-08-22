package concurrency is
	protected type Semaphore(N : Positive) is
		entry acquire;
		procedure Release;
		function count return Natural;
	private
		Using : Natural := 0;
		Max : Positive := N;
	end Semaphore;
end concurrency;
