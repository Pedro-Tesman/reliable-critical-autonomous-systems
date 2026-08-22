package body Concurrency is

	protected body Semaphore is
	entry Acquire when Using < Max is
	begin
		Using := Using + 1;
	end Acquire;

	procedure Release is
	begin
		if Using > 0 then
			Using := Using - 1;
		end if;
	end Release;

	function Count return Natural is
	begin
		return Using;
	end Count;
end Semaphore;
end Concurrency;
