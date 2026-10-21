with relib.messages;
with relib.protocol;
with System.Storage_Elements; use System.Storage_Elements;

generic
    with package Protocol is new relib.Protocol (<>);
package relib.communicator is

    -- Comunicator
    Default_Capacity : constant Positive :=
       32; -- Ammount of messages until start discarding

    type Communicator is
       new Protocol.Proto_Observer.Concurrent_Observer
             (Default_Capacity) with private;

    procedure Init (Self : in out Communicator; Addr : relib.messages.Address; use_geo : Boolean := false);

    procedure Close (Self : in out Communicator);

    function Send
       (Self : in out Communicator; Msg : in Storage_Array) return Boolean;

    function Receive
       (Self      : in out Communicator;
        Msg       : out Storage_Array;
        From      : out relib.messages.Address;
        Timestamp : out relib.messages.Timestamp;
        Pos       : out relib.messages.Position) return Boolean;

    -- deixado aqui por causa de compatibilidade com os testes antigos
    function Receive
       (Self : in out Communicator;
        Msg  : out Storage_Array;
        From : out relib.messages.Address) return Boolean;

    -- type herritage
    subtype Statistics_Type is protocol.Statistics_Type;
    subtype Statistics_Snapshot is protocol.Statistics_Snapshot;

    --  returns net stats snapshots collected by the NIC
    --  average latency must be computed automatically at the end of the sequence
    function Statistics
       (Self : in out Communicator) return protocol.Statistics_Snapshot;

private

    type Communicator is
       new protocol.Proto_Observer.Concurrent_Observer (Default_Capacity)
    with record
        Channel : protocol.Protocol;
        Addr    : relib.messages.Address;
    end record;

end relib.communicator;
