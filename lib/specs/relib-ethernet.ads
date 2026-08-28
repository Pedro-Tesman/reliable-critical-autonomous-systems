with System.Storage_Elements;

package relib.ethernet is
    type Address is new System.Storage_Elements.Storage_Array (0 .. 5);
    type Protocol is new Integer;
    type Frame is new System.Storage_Elements.Storage_Array (0 .. 63);
end relib.ethernet;
