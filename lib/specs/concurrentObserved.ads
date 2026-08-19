with obslib.observer; use obslib.observer;

package obslib.observed is
	type Conditional_Data_Observed is interface;

	type Observers is Array (Integer range <>) of ConcurrentObserver;
	type ConcurrentObserved is abstract tagged record
		observers : Observers;
	end record;

	procedure attach(self : in out ConcurrentObserved; other : in ConcurrentObserver; condition : in C) is abstract;
	procedure detach(self : in out ConcurrentObserved; other : in ConcurrentObserver; condition : in C) is abstract;

	function notify(self : in out ConcurrentObserved; condition : in C; data : in D) return Boolean is abstract;
end obslib.observed;
