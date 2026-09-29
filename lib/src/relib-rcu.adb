with relib.ethernet; use relib.ethernet;

package body relib.RCU is
    overriding procedure Update
      (Self      : in out RCU;
       Condition : in     relib.ethernet.ProtocolNumber;
       Data      : in     NETNIC.FrameBuffer_Access) is
        ret : Integer;
    begin
        -- If we have received something on NETNIC, throw to IPC
        ret := Self.IPC_Nic.Send (pBroadcast, PROTO_INTERNAL, Data.Data);
        pragma Unreferenced (Ret);
    end;

    overriding procedure Update
      (Self      : in out RCU;
       Condition : in     relib.ethernet.ProtocolNumber;
       Data      : in     IPCNIC.FrameBuffer_Access) is
        ret : Integer;
    begin
        -- If we received something on IPCNIC, we may throw to NET
        if (Condition = PROTO_EXTERNAL) then
            ret := Self.NET_Nic.Send (pBroadcast, PROTO_INTERNAL, Data.Data);
        end if;
        pragma Unreferenced (Ret);
    end;
end relib.RCU;
