package body concurrency is

    protected body Semaphore is

        entry P when Value > 0 is
        begin
            Value := Value - 1;
        end P;

        procedure V is
        begin
            if Value < Max then
                Value := Value + 1;
            end if;
        end V;

        function Count return Natural is
        begin
            return Value;
        end Count;

    end Semaphore;

end concurrency;
