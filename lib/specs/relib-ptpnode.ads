with Interfaces.C; use  Interfaces.C;
with System;
with relib.Engine.NETEngine;
with relib.ethernet;
with relib.nic;
with relib.messages;

package relib.ptpnode is
    package NETNIC is new relib.nic (relib.Engine.NETEngine.NETEngine);

    Default_Max_Observers : constant Positive := 8;
    Default_Buffer_Size   : constant Positive := 128;

    type ptpn is limited new NETNIC.Observer with private;

    overriding procedure Update
      (Self      : in out ptpn;
       Condition : in     relib.ethernet.ProtocolNumber;
       Data      : in     NETNIC.FrameBuffer_Access);

    procedure Init (Self : aliased in out ptpn; Is_Master : Boolean := False);
private
    type State_Type is (WAIT_SYNC, WAIT_FOLLOW_UP, WAIT_DELAY_RESP);


    task type Timer_Task is
       entry Start (Ow : System.Address);
    end Timer_Task;

    type ptpn is limited new NETNIC.Observer with record
        nic : aliased NETNIC.NIC (Default_Max_Observers, Default_Buffer_Size);
        syncing : Boolean := False;
        Is_Master : Boolean := False;
        State : State_Type := WAIT_SYNC;
        
        -- FSM Variables
        Seq, Sp_Seq : Natural := 0;
        T1, T2, T3, T4 : relib.messages.Timestamp := 0;
        Mean_Delay : relib.messages.Timestamp := 0;
        Have_Delay : Boolean := False;
        Cur_Slave : relib.messages.Address;
        My_Round : Boolean := False;
        Time_Since_Last : Natural := 0;
        Timer : Timer_Task;
    end record;

    type ptpn_Access is access all ptpn;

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
