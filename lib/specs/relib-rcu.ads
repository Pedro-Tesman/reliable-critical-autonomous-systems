with relib.Engine.IPCEngine;
with relib.Engine.NETEngine;
with relib.ethernet;
with relib.nic;

with Interfaces.C;
package relib.RCU is

    package NETNIC is new relib.nic (relib.Engine.NETEngine.NETEngine);

    generic
        N_Proc : Interfaces.C.int := 3;
    package IPC_Generic is
        package IPCEngine_Inst is new relib.Engine.IPCEngine (N_Proc);
        package IPCNIC is new relib.nic (IPCEngine_Inst.IPCEngine);
    end IPC_Generic;

    package IPC_Default is new IPC_Generic (N_Proc => 3);
    use IPC_Default;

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
