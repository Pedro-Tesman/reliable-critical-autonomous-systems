package body relib.ethernet is
    protected body Statistics is

        procedure On_Tx (Bytes : in Natural) is
        begin
            Tx_Packets := Tx_Packets + 1;
            Tx_Bytes   := Tx_Bytes + Unsigned_64 (Bytes);
        end On_Tx;

        procedure On_Rx (Bytes : in Natural) is
        begin
            Rx_Packets := Rx_Packets + 1;
            Rx_Bytes   := Rx_Bytes + Unsigned_64 (Bytes);
        end On_Rx;

        function Get_Snapshot return Statistics_Snapshot is
        begin
            return (Tx_Packets => Tx_Packets,
                    Tx_Bytes   => Tx_Bytes,
                    Rx_Packets => Rx_Packets,
                    Rx_Bytes   => Rx_Bytes);
        end Get_Snapshot;

    end Statistics;

    procedure Free_Buffer (B : in out FrameBuffer_Access) is
    begin
        if B /= null then
            B.In_Use := False;
            B.Size   := 0;
            B        := null;
        end if;
    end Free_Buffer;

end relib.ethernet;
