with relib.Engine.NETEngine;
with relib.ethernet;
with relib.nic;

package ptpnode is
    package NETNIC is new relib.nic (relib.Engine.NETEngine.NETEngine);

    Default_Max_Observers : constant Positive := 8;
    Default_Buffer_Size   : constant Positive := 128;

    type ptpn is limited new NETNIC.Observer with private;

    overriding procedure Update
      (Self      : in out ptpn;
       Condition : in     relib.ethernet.ProtocolNumber;
       Data      : in     NETNIC.FrameBuffer_Access);

private
    type ptpn is limited new NETNIC.Observer with record
        Net_Nic : aliased NETNIC.NIC (Default_Max_Observers, Default_Buffer_Size);
    end record;
end ptpnode;
