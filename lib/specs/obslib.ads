generic
   type D is private;

   type C is private;
   pragma Unreferenced (C);

   with procedure Free_Data (Item : in out D) is null;
   pragma Unreferenced (Free_Data);
package obslib is
end obslib;
