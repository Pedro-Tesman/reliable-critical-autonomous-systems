package body ptpnode is
    overriding procedure Update
      (Self      : in out ptpn;
       Condition : in     relib.ethernet.ProtocolNumber;
       Data      : in     NETNIC.FrameBuffer_Access) is
    begin
        null;
    end Update;

end ptpnode;
