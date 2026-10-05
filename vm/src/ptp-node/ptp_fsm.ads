with System.Storage_Elements; use System.Storage_Elements;
with relib.messages;
with relib.engine.NetEngine;
with relib.nic;
with relib.protocol;
with relib.communicator;
with PTP_Messages; use PTP_Messages;

package PTP_FSM is

   package Net_NIC_Pkg is new relib.nic (Engine => relib.engine.NetEngine.NetEngine);
   package Net_Protocol is new relib.protocol (nic => Net_NIC_Pkg);
   package Net_Communicator is new relib.communicator (Protocol => Net_Protocol);
   type Communicator_Access is access all Net_Communicator.Communicator;


   -- FSM para o Mestre (Master)
   protected type Master_Node is
      -- Eventos de entrada
      procedure On_Syncplease (Msg : in Syncplease_Msg; Sender : in relib.messages.Address);
      procedure On_Delay_Req  (Msg : in Delay_Req_Msg; T4 : in PTP_Timestamp);
      
      -- Helper para inicializar referncia ao Communicator
      procedure Set_Communicator (Comm : Communicator_Access);
   private
      -- Varivel de estado para bloqueio orientado a eventos
      Is_Syncing : Boolean := False;
      
      -- Contexto da rodada atual
      Cur_Slave  : relib.messages.Address;
      Seq        : Integer range 0 .. 65535 := 0;
      
      -- Referncia para envio de mensagens
      Comm_Ptr   : Communicator_Access;
   end Master_Node;


   type Slave_State is (WAIT_SYNC, WAIT_FOLLOW_UP, WAIT_DELAY_RESP);
   -- FSM para o Escravo (Slave)
   protected type Slave_Node is
      -- Eventos de rede
      procedure On_Sync       (Msg : in Sync_Msg; T2_Instant : in PTP_Timestamp);
      procedure On_Follow_Up  (Msg : in Follow_Up_Msg);
      procedure On_Delay_Resp (Msg : in Delay_Resp_Msg);
      
      -- Evento de timer 
      procedure On_Timer_Tick;
      
      procedure Set_Communicator (Comm : Communicator_Access; 
                                  My_Addr : relib.messages.Address);
      
      -- Define o intervalo X aps o teste de clock drift no init
      procedure Set_Interval (X_Ms : Integer);
   private
      State : Slave_State := WAIT_SYNC;
      
      -- Identidade
      My_Address  : relib.messages.Address;
      
      -- Temporizao
      Interval_Ms     : Integer := 1000; -- Valor padro, sobrescrito via Set_Interval
      Time_Since_Last : Integer := 0;
      
      -- Contexto da rodada
      My_Round    : Boolean := False;
      Seq         : Integer range 0 .. 65535 := 0;
      Sp_Seq      : Integer range 0 .. 65535 := 0;
      
      T1, T2, T3, T4 : PTP_Timestamp := 0;
      Mean_Delay     : PTP_Timestamp := 0;
      Have_Delay     : Boolean := False;
      
      Comm_Ptr       : Communicator_Access;
   end Slave_Node;

end PTP_FSM;
