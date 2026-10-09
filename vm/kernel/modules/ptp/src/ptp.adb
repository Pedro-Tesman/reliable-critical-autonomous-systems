package body PTP is
    procedure Printk_C (S : String);
    pragma Import (C, Printk_C, "ptp_printk");

    type Timestamp is range 0 .. 2**64 - 1;
    for Timestamp'Size use 64;
    pragma Convention (C, Timestamp);

    type Timestamp_Diff is range -(2**63) .. 2**63 - 1;
    for Timestamp_Diff'Size use 64;
    pragma Convention (C, Timestamp_Diff);

    function Diff (A, B : Timestamp) return Timestamp_Diff is
    begin
        return Timestamp_Diff (A) - Timestamp_Diff (B);
    end Diff;

    offset : Timestamp_Diff := 0;
    valst1 : Timestamp := 0;
    valst2 : Timestamp := 0;

    function Ada_Read_Offset return Timestamp_Diff;
    pragma Export (C, Ada_Read_Offset, "ada_read_offset");

    function Ada_Read_Offset return Timestamp_Diff is
    begin
        return offset;
    end Ada_Read_Offset;

    procedure Ada_Write_Pair (A : Timestamp; B : Timestamp);
    pragma Export (C, Ada_Write_Pair, "ada_write_pair");

    procedure Ada_Write_Pair (A : Timestamp; B : Timestamp) is
    begin
        if valst1 = 0 then
            valst1 := A;
            valst2 := B;
        else
            offset := offset - (Diff(valst2, valst1) - Diff(B, A)) / 2;

            valst1 := 0;
            valst2 := 0;
        end if;
    end Ada_Write_Pair;

    procedure Ada_Init_Module;
    pragma Export (C, Ada_Init_Module, "ada_init_module");
    procedure Ada_Init_Module is
    begin
        Printk_C ("ada init");
    end Ada_Init_Module;

    procedure Ada_Cleanup_Module;
    pragma Export (C, Ada_Cleanup_Module, "ada_cleanup_module");
    procedure Ada_Cleanup_Module is
    begin
        Printk_C ("ada cleanup");
    end Ada_Cleanup_Module;

end PTP;
