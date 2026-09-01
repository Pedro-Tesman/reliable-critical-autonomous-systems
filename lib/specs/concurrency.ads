package concurrency is

    protected type Semaphore (Max : Positive) is
        entry P;
        procedure V;
        function Count return Natural;
    private
        Value : Natural := 0;
    end Semaphore;

end concurrency;
