with concurrency; use concurrency;

package obslib.observer is
	type Conditional_Data_Observer is interface;

	type dataArray is Array(Integer range <>) of D;
        type ConcurrentObserver(N : Positive) is abstract tagged record
		semaphore : Semaphore(N);
		data : dataArray;
	end record;

        procedure update(self : access ConcurrentObserver; condition : access C; data : access D) is abstract;
        procedure updated(self : access ConcurrentObserver; data : access D) is abstract;

end obslib.observer;
