with System.Storage_Elements; use System.Storage_Elements;
with Interfaces.C; use Interfaces.C;
with System; use System;
with relib.ethernet;

package relib.engine is

    subtype MAC is ethernet.Address;
    subtype EthProtocol is ethernet.Protocol;

    type Engine is abstract tagged limited record
        null;
    end record;

    procedure open (self : in out Engine) is abstract;
    procedure stop (self : in out Engine) is abstract;

    function send (self : in out Engine; to : in MAC; prot : EthProtocol; data : in Storage_Array) return Integer is abstract;
    function wait_for_packet (self : in out Engine; timeout : int := -1) return Boolean is abstract;
    function recv (self : in out Engine; from : out MAC; prot : out EthProtocol; data : out Storage_Array) return Integer is abstract;

end relib.engine;
