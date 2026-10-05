package body PTP is
    procedure Printk_C (S : String);
    pragma Import (C, Printk_C, "ptp_printk");

    type U64 is mod 2 ** 64;
    for U64'Size use 64;
    pragma Convention (C, U64);

    offset : U64 := 0;
    valst1 : U64 := 0;
    valst2 : U64 := 0;

    function Ada_Read_Offset return U64;
    pragma Export (C, Ada_Read_Offset, "ada_read_offset");

    function Ada_Read_Offset return U64 is
    begin
        return offset;
    end Ada_Read_Offset;

    procedure Ada_Write_Pair (A : U64; B : U64);
    pragma Export (C, Ada_Write_Pair, "ada_write_pair");

    procedure Ada_Write_Pair (A : U64; B : U64) is
    begin
        if valst1 = 0 then
            valst1 := A;
            valst2 := B;
        else
            offset := offset + (valst2 - valst1) - (B - A);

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
