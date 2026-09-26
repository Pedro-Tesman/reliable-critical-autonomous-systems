with System.Storage_Elements; use System.Storage_Elements;
with Interfaces.C; use Interfaces.C;
with System; use System;
with relib.ethernet;

package relib.engine with SPARK_Mode => On is

    subtype MAC is ethernet.PhysicalAddress;
    subtype EthProtocol is ethernet.ProtocolNumber;

    type Engine is abstract tagged limited record
        null;
    end record;

    procedure open (self : in out Engine) is abstract
      with Depends => (Self => Self);
    procedure stop (self : in out Engine) is abstract
      with Depends => (Self => Self);

    procedure send (self : in out Engine; to : in MAC; prot : EthProtocol; data : in Storage_Array; code : out Integer) is abstract;
    procedure wait_for_packet (self : in out Engine; timeout : int := -1; isUp : out Boolean) is abstract;
    procedure recv (self : in out Engine; from : out MAC; prot : out EthProtocol; data : out Storage_Array; code : out Integer) is abstract;

    --  Returns the hardware (MAC) address assigned to this engine.
    --  Each concrete engine must override this.
    function get_mac (self : Engine) return MAC is abstract;

end relib.engine;
