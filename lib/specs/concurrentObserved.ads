with obslib.observer; use obslib.observer;

package obslib.observed is
	type Observers is Array (Integer range <>) of ConcurrentObserver;
	type ConcurrentObserved is abstract tagged record
		observers : Observers;
	end type;

	procedure attach(self : in out ConcurrentObserved; other : in ConcurrentObserver; condition : in C) is abstract;
	procedure detach(self : in out ConcurrentObserved; other : in ConcurrentObserver; condition : in C) is abstract;

	function notify(condition : in C; data : in D) return Boolean is abstract;
end obslib.observed;
