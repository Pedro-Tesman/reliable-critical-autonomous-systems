with System.Storage_Elements;
with Interfaces;

package relib.ethernet is
    type Address is new System.Storage_Elements.Storage_Array (0 .. 5);
    type Protocol is new Interfaces.Unsigned_16 range 16#0600# .. 16#FFFF#; -- aura
end relib.ethernet;
