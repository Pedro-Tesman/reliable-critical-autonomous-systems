with Interfaces.C; use  Interfaces.C;
with relib.Engine.NETEngine;
with relib.ethernet;
with relib.nic;

package relib.ptpnode is
    package NETNIC is new relib.nic (relib.Engine.NETEngine.NETEngine);

    Default_Max_Observers : constant Positive := 8;
    Default_Buffer_Size   : constant Positive := 128;

    type ptpn is limited new NETNIC.Observer with private;

    overriding procedure Update
      (Self      : in out ptpn;
       Condition : in     relib.ethernet.ProtocolNumber;
       Data      : in     NETNIC.FrameBuffer_Access);

    procedure Init (Self : in out ptpn);
    procedure Main_Loop;
private
    type ptpn is limited new NETNIC.Observer with record
        nic : aliased NETNIC.NIC (Default_Max_Observers, Default_Buffer_Size);
        syncing : Boolean;
    end record;

    type TSPair is record
        A : unsigned_long;
        B : unsigned_long;
    end record;

    pragma Convention (C, TSPair);

    for TSPair'Size use 128;
    for TSPair'Alignment use 8;

    for TSPair use record
        A at 0 range 0 .. 63;
        B at 8 range 0 .. 63;
    end record;
end relib.ptpnode;
