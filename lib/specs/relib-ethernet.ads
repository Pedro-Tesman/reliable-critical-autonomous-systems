with System.Storage_Elements;
with Interfaces; use Interfaces;

package relib.ethernet is
    type Address is new System.Storage_Elements.Storage_Array (0 .. 5);
    type Protocol is new Integer;
    type Frame is new System.Storage_Elements.Storage_Array (0 .. 63);

    type Statistics_Snapshot is record
        Tx_Packets : Unsigned_64 := 0;
        Tx_Bytes   : Unsigned_64 := 0;
        Rx_Packets : Unsigned_64 := 0;
        Rx_Bytes   : Unsigned_64 := 0;
    end record;

    protected type Statistics is
        --  Records a transmission event with 'Bytes' bytes sent.
        procedure On_Tx (Bytes : in Natural);

        --  Records a reception event with 'Bytes' bytes received.
        procedure On_Rx (Bytes : in Natural);

        --  Returns an atomic and consistent copy of all the counters.
        function Get_Snapshot return Statistics_Snapshot;
    private
        Tx_Packets : Unsigned_64 := 0;
        Tx_Bytes   : Unsigned_64 := 0;
        Rx_Packets : Unsigned_64 := 0;
        Rx_Bytes   : Unsigned_64 := 0;
    end Statistics;

end relib.ethernet;
