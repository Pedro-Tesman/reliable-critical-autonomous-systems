with relib.Engine.IPCEngine;
with relib.Engine.NETEngine;
with relib.ethernet;
with relib.nic;

package relib.RCU is

    package NETNIC is new relib.nic (relib.Engine.NETEngine.NETEngine);
    package IPCNIC is new relib.nic (relib.Engine.IPCEngine.IPCEngine);

    Default_Max_Observers : constant Positive := 8;
    Default_Buffer_Size   : constant Positive := 128;

    type RCU is limited
        new NETNIC.Observer
        and IPCNIC.Observer
        with private;

    overriding procedure Update
      (Self      : in out RCU;
       Condition : in     relib.ethernet.ProtocolNumber;
       Data      : in     NETNIC.FrameBuffer_Access);

    overriding procedure Update
      (Self      : in out RCU;
       Condition : in     relib.ethernet.ProtocolNumber;
       Data      : in     IPCNIC.FrameBuffer_Access);

private
    type RCU is limited new NETNIC.Observer and IPCNIC.Observer with record
        Net_Nic : aliased NETNIC.NIC (Default_Max_Observers, Default_Buffer_Size);
        Ipc_Nic : aliased IPCNIC.NIC (Default_Max_Observers, Default_Buffer_Size);
    end record;

end relib.RCU;
