with obslib.observer; use obslib.observer;
with Standard;

package obslib.observed is
	type Conditional_Data_Observed is interface;

	type Observers is Array (Integer range <>) of ConcurrentObserver;

	type ConcurrentObserved is abstract tagged record
		observers : Observers;
	end record;

	procedure attach(self : access ConcurrentObserved; other : access ConcurrentObserver; condition : in C) is abstract;
	procedure detach(self : access ConcurrentObserved; other : access ConcurrentObserver; condition : in C) is abstract;

	function notify(self : access ConcurrentObserved; condition : access C; data : access D) return Boolean is abstract;
end obslib.observed;
