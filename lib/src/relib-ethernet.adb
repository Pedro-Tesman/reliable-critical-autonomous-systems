package body relib.ethernet is

    ---------------------------------------------------------------------------
    --  Statistics — protected body
    --
    --  O protected body em Ada garante exclusão mútua implícita em todos os
    --  subprogramas da seção pública: ao entrar em On_Tx, On_Rx ou
    --  Get_Snapshot, a runtime trava o objeto; ao sair, destrava.
    --  Isso é equivalente ao fetch_add(memory_order_relaxed) do C++, mas com
    --  semântica de consistência sequencial completa (padrão Ada).
    ---------------------------------------------------------------------------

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

end relib.ethernet;
