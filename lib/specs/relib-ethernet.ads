with System.Storage_Elements;
with Interfaces; use Interfaces;

package relib.ethernet is
    type Address is new System.Storage_Elements.Storage_Array (0 .. 5);
    type Protocol is new Integer;
    type Frame is new System.Storage_Elements.Storage_Array (0 .. 63);

    type FrameBuffer is record
        Data   : Frame;
        In_Use : Boolean := False;
        Size   : Natural := 0;
        Owner  : Natural := 0;
    end record;

    type FrameBuffer_Pool is array (Positive range <>) of aliased FrameBuffer;

    type FrameBuffer_Access is access all FrameBuffer;

    ---------------------------------------------------------------------------
    --  Statistics
    --
    --  Contabiliza pacotes e bytes transmitidos (Tx) e recebidos (Rx) pela NIC.
    --  Equivalente ao Ethernet::Statistics do reliable-comms-lib (C++).
    --
    --  Em Ada, o protected type garante acesso mutuamente exclusivo entre a
    --  task Receive_Data_Task (que chama On_Rx assincronamente) e qualquer
    --  chamada de Send vinda da tarefa principal — sem necessidade de mutexes
    --  explícitos, de forma análoga ao uso de std::atomic no C++.
    ---------------------------------------------------------------------------

    --  Snapshot imutável para leitura; retornado por Get_Snapshot.
    type Statistics_Snapshot is record
        Tx_Packets : Unsigned_64 := 0;
        Tx_Bytes   : Unsigned_64 := 0;
        Rx_Packets : Unsigned_64 := 0;
        Rx_Bytes   : Unsigned_64 := 0;
    end record;

    protected type Statistics is
        --  Registra um evento de transmissão com 'Bytes' bytes enviados.
        procedure On_Tx (Bytes : in Natural);

        --  Registra um evento de recepção com 'Bytes' bytes recebidos.
        procedure On_Rx (Bytes : in Natural);

        --  Retorna uma cópia atômica e consistente de todos os contadores.
        function Get_Snapshot return Statistics_Snapshot;
    private
        Tx_Packets : Unsigned_64 := 0;
        Tx_Bytes   : Unsigned_64 := 0;
        Rx_Packets : Unsigned_64 := 0;
        Rx_Bytes   : Unsigned_64 := 0;
    end Statistics;

end relib.ethernet;
