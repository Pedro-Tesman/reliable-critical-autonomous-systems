with Ada.Text_IO;              use Ada.Text_IO;
with relib.nic;
with System.Storage_Elements;  use System.Storage_Elements;

with relib.communicator;       use relib.communicator;
with relib.message;            use relib.message;
with relib.protocol;

procedure Main is

	-- Ponto de comunicacao do agente (tudo roda por baixo dele)
	Comm        : relib.communicator.Communicator;
	My_Port     : constant relib.protocol.Address := (paddr => (others => 0), port_num => 0);
	Sender_Port : relib.protocol.Address;

	-- Mensagens da Etapa 1
	Tx_Msg      : relib.message.Message;
	Rx_Msg      : relib.message.Message;

	Prot        : relib.protocol.Protocol;

	Test_String : constant String := "Ping Loopback - Etapa 1";
	Ok          : Boolean;

begin
	Put_Line ("--- Iniciando Teste via Communicator ---");

	-- 1. Inicializa apenas o endpoint de comunicacao
	Comm.Init (Addr => My_Port);

	-- 2. Monta o payload da mensagem
	for I in Test_String'Range loop
		Tx_Msg.Data (Storage_Offset (I - Test_String'First)) :=
		  Storage_Element (Character'Pos (Test_String (I)));
	end loop;

	-- 3. Envia atraves do Communicator (Broadcast no meio fisico)
	Put_Line ("[>] Enviando mensagem...");
	Ok := Comm.Send (Tx_Msg);

	if not Ok then
		Put_Line ("[-] Erro ao enviar.");
		return;
	end if;

	-- 4. Aguarda a recepcao bloqueante (Observer::Updated)
	Put_Line ("[+] Aguardando retorno no loopback...");
	Ok := Comm.Receive (Rx_Msg, Sender_Port);

	if Ok then
		declare
			Received_Text : String (1 .. Natural (Rx_Msg.data'Length));
		begin
			for I in 1 .. Natural (Rx_Msg.data'Length) loop
				Received_Text (I) :=
				  Character'Val (Rx_Msg.Data (Storage_Offset (I - 1)));
			end loop;

			Put_Line ("[V] Mensagem recebida com sucesso: """ & Received_Text & """");
		end;
	else
		Put_Line ("[-] Falha ao receber mensagem.");
	end if;

	-- 5. Encerra o endpoint
	Comm.Close;
	Put_Line ("--- Teste Concluido ---");

end Main;
