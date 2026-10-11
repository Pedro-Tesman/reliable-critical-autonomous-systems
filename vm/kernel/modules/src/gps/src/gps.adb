package body GPS is

   procedure Printk_C (S : String);
   pragma Import (C, Printk_C, "gps_printk");

   type U64 is mod 2 ** 64;
   for U64'Size use 64;
   pragma Convention (C, U64);

   type I64 is range -(2**63) .. 2**63 - 1;
   for I64'Size use 64;

   Started : Boolean := False;
   T0      : U64 := 0;
   V0_X    : I64 := 0;
   V0_Y    : I64 := 0;
   A_X     : I64 := 0;
   A_Y     : I64 := 0;

   Seed : U64 := 16#DEADBEEF_CAFEBABE#;

   function Next_Random return U64 is
   begin
      Seed := Seed * 6364136223846793005 + 1442695040888963407;
      return Seed;
   end Next_Random;

   function Rand_Range (Lo, Hi : I64) return I64 is
      N : constant U64 := U64 (Hi - Lo + 1);
   begin
      return Lo + I64 (Next_Random mod N);
   end Rand_Range;

   procedure Ada_Read_Position (X, Y : access I64; Now : U64);
   pragma Export (C, Ada_Read_Position, "ada_read_position");

   procedure Ada_Read_Position (X, Y : access I64; Now : U64) is
      T_Us      : U64;
      T_S       : I64;
      Disp_X_Mm : I64;
      Disp_Y_Mm : I64;
      X_M       : I64;
      Y_M       : I64;
   begin
      if not Started then
         T0    := Now;
         Seed  := Seed xor Now;
         V0_X  := Rand_Range (-30_000, 30_000);
         V0_Y  := Rand_Range (-30_000, 30_000);
         A_X   := Rand_Range (-5_000, 5_000);
         A_Y   := Rand_Range (-5_000, 5_000);
         Started := True;
      end if;

      if Now <= T0 then
         X.all := 0;
         Y.all := 0;
         return;
      end if;

      T_Us := Now - T0;
      T_S  := I64 (T_Us / 1_000_000);

      Disp_X_Mm := V0_X * T_S + A_X * T_S * T_S / 2;
      Disp_Y_Mm := V0_Y * T_S + A_Y * T_S * T_S / 2;

      X_M := Disp_X_Mm / 1000;
      Y_M := Disp_Y_Mm / 1000;

      X.all := X_M;
      Y.all := Y_M;
   end Ada_Read_Position;

   procedure Ada_Init_Module;
   pragma Export (C, Ada_Init_Module, "ada_init_module");
   procedure Ada_Init_Module is
   begin
      Started := False;
      Printk_C ("gps ada init");
   end Ada_Init_Module;

   procedure Ada_Cleanup_Module;
   pragma Export (C, Ada_Cleanup_Module, "ada_cleanup_module");
   procedure Ada_Cleanup_Module is
   begin
      Printk_C ("gps ada cleanup");
   end Ada_Cleanup_Module;

end GPS;
