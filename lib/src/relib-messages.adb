package body relib.messages is

    function "-" (A, B : Timestamp) return Timestamp_Diff is
    begin
        return Timestamp_Diff (A) - Timestamp_Diff (B);
    end "-";

end relib.messages;
