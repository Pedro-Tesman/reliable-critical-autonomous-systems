with concurrency; use concurrency;

package obslib.observer is
	type Conditional_Data_Observer is interface;

	type dataArray is Array(Integer range <>) of D;
        type ConcurrentObserver(N : Positive) is abstract tagged record
		semaphore : Semaphore(N);
		data : dataArray;
	end record;

        procedure update(self : in out ConcurrentObserver; condition : in C; data : in D) is abstract;
        procedure updated(self : in out ConcurrentObserver; data : out D) is abstract;

end obslib.observer;
