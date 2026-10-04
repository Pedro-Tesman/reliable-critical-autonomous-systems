with System.Storage_Elements; use System.Storage_Elements;
with Interfaces;

package relib.ethernet is
    type PhysicalAddress is new Storage_Array (0 .. 5);
    type ProtocolNumber is new Interfaces.Unsigned_16 range 16#0600# .. 16#FFFF#; -- aura

    pBroadcast : constant PhysicalAddress := (others => 16#FF#);

    PROTO_INTERNAL : constant ProtocolNumber := 16#7373#;
    PROTO_EXTERNAL : constant ProtocolNumber := 16#6767#;
    PROTO_PTP : constant relib.ethernet.ProtocolNumber := 16#f0da#;

    MTU   : constant Positive := 512;
end relib.ethernet;
