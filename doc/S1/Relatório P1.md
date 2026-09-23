## RELATÓRIO INE5424 Sistemas Operacionais II (2026/2)

RELib: Biblioteca de Comunicação para Sistemas Autônomos Críticos

Alunos: Pedro Henrique Tesman, Thiago Seberino Pereira

## 1. VISÃO GERAL DA ARQUITETURA

O projeto implementa uma biblioteca de comunicação confiável para sistemas autônomos críticos, ambientada no cenário de veículos autônomos conectados em rede. O cenário físico é composto por múltiplas VMs QEMU interligadas por uma rede virtual privada (multicast UDP sobre socket), em que cada VM representa um veículo autônomo e cada processo POSIX dentro da VM representa um componente (sensor, powertrain, ECU etc.).

A pilha de comunicação é organizada em quatro camadas principais, da mais baixa para a mais alta:

Communicator <-- ponto final usado pelo código cliente (bloqueia em Receive)

|

v

- Protocol <-- multiplexa por Port; escreve/lê o cabeçalho de protocolo | v é um Conditional_Data_Observer

NIC

|

v

- Engine <-- raw socket AF_PACKET (SOCK_RAW), Ethernet puro, sem IP

Todas as interfaces assíncronas entre camadas são gerenciadas pela biblioteca genérica obslib, que implementa o padrão Observer/Observed em duas variantes (síncrona e assíncrona/concorrente), conforme exigido pelo enunciado.

A escolha por Ada se deu pelas seguintes razões técnicas:

- \- Tasking e Protected Objects são nativos da linguagem (sem libpthread external);

- \- Tipagem forte com discriminantes e faixas verificadas em tempo de compilação;

\- Acesso a POSIX via Interfaces.C + bindings próprios (rawsockets.ads), sem abstração adicional sobre o que C++/libc ofereceria;

\- Modelo de concorrência sem race conditions não detectadas: o compilador exige que objetos limitados compartilhados sejam protected types.

é um Concurrent_Observer<FrameBuffer_Access, Port>

- <-- pool fixo de FrameBuffer; endereço MAC; Observer/Observed usa internamente

## 2. ESTRUTURA DAS CLASSES PRINCIPAIS

- 2.1 obslib (lib/specs/obslib.ads, obslib-observer.ads, obslib-observed.ads)

Pacote genérico parametrizado por dois tipos:

- \- D : tipo do dado transportado (Data)

- \- C : tipo da condição de filtragem (Condition)


Instanciado com parâmetros concretos em cada camada da pilha:

- \- Na NIC: obslib(D => FrameBuffer_Access, C => ProtocolNumber)

- \- No Protocol: obslib(D => FrameBuffer_Access, C => Port)

O pacote raiz (obslib) é vazio e serve apenas como namespace de agrupamento.

## 2.1.1 obslib.Observer

Define dois tipos:

- a) Conditional_Data_Observer (interface limitada)

- \- Método abstrato: Update(Condition, Data)

- \- Acesso: Conditional_Data_Observer_Access

- b) Concurrent_Observer (tipo concreto, herda de Conditional_Data_Observer)

- \- Discriminante: Capacity (tamanho da fila interna)

- \- Internamente mantém um Bounded_Queue (protected type circular FIFO)

- \- Update(C, D): insere D na fila (descarta o mais antigo se cheia)

- \- Updated: bloqueia (entry) até a fila ter ao menos um item, retorna D

- \- A fila é um protected type com entry Pop (bloqueante quando vazia) e procedure Push (derruba o mais antigo quando cheia )

Define dois tipos (ambos com discriminante Max_Observers):

- a) Conditionally_Data_Observed

- \- Armazena tabela de pares (Observer, Condition, Used)

- \- Attach: registra um observer para uma condição

- \- Detach: remove o registro

- \- Notify(Condition, Data): itera pela tabela e chama Update em todos os observers cujo Cond casa com Condition (chamada síncrona, no contexto de quem notifica)

- \- Mesma estrutura, porém referencia Concurrent_Observer_Access

- \- Notify filtra estritamente por condição (sem bypass)

## 2.1.2 obslib.Observed

## b) Concurrent_Observed

## 2.2 relib.ethernet (lib/specs/relib-ethernet.ads)

Define os tipos de baixo nível que circulam por toda a pilha:

- \- Address: array de 6 bytes (MAC IEEE 802.3)

\- Protocol: inteiro (EtherType)

- \- Frame: array de 64 bytes (tamanho mínimo de frame Ethernet)

- \- FrameBuffer: record com Data(Frame), In_Use(Boolean), Size(Natural), Owner(Natural) (metadados de controle do pool de buffers)

- \- FrameBuffer_Pool: array aberto de FrameBuffer

- \- FrameBuffer_Access: access all FrameBuffer


Statistics (protected type): - On_Tx(Bytes): registra evento de transmissão - On_Rx(Bytes): registra evento de recepção - Get_Snapshot: retorna cópia atômica dos contadores (Tx_Packets, Tx_Bytes, Rx_Packets, Rx_Bytes)

2.3 relib.engine

(lib/specs/relib-engine.ads, lib/src/relib-engine.adb)

Encapsula o acesso direto ao raw socket POSIX. É a camada mais baixa e a única que toca o kernel diretamente.

Campos internos do record Engine:

- \- e_mac: MAC (endereço físico local)

- \- fd: int (file descriptor do socket AF_PACKET)

- \- addr: sockaddr_ll (estrutura de endereço POSIX de baixo nível)

- \- epoll_fd: int (fd do epoll para espera eficiente de pacotes)

\- event_fd: int (eventfd para sinalização de parada da task)

\- running: Boolean

## Métodos:

- \- open: abre o socket AF_PACKET/SOCK_RAW, descobre o ifindex de "lo" via ioctl(SIOCGIFINDEX), faz bind, coloca o socket em O_NONBLOCK, cria epoll_fd e event_fd, registra ambos no epoll (socket com EPOLLIN|EPOLLET em modo Edge-Triggered; eventfd com EPOLLIN).

- \- send(to, prot, data): monta um frame Ethernet completo (dst MAC, src MAC, EtherType, payload) e envia via sendto.

- \- wait_for_packet(timeout): bloqueia em epoll_wait; retorna True se chegou pacote de rede, False se o eventfd foi sinalizado (pedido de parada) ou timeout expirou.

- \- recv(from, prot, data): chama recvfrom e extrai MAC de origem e EtherType do frame recebido.

- \- stop: escreve 1 no eventfd, desbloqueando wait_for_packet com False.

Decisão de design epoll vs. SIGIO:

O enunciado exige recepção assíncrona sem rendezvous. A solução adotada usa epoll com Edge-Triggered em uma task dedicada (Receive_Data_Task na NIC), que dorme em epoll_wait e acorda apenas quando há dado real, sem polling ativo. O eventfd permite encerramento gracioso da task sem matar o processo.

(lib/specs/relib-nic.ads, lib/src/relib-nic.adb)

Camada de gerenciamento de hardware de rede. É o primeiro ponto de entrada do padrão Observer/Observed na pilha.

Instancia obslib com:

- \- NIC_Obslib : obslib(D => FrameBuffer_Access, C => ProtocolNumber)

- \- NIC_Observer : NIC_Obslib.Observer

- \- NIC_Observed : NIC_Obslib.Observed(Observer_Pkg => NIC_Observer)

## 2.4 relib.nic


## Tipos exportados:

- \- Address (alias de ethernet.Address - MAC 6 bytes)

- \- ProtocolNumber (alias de ethernet.Protocol - EtherType)

- \- FrameBuffer, FrameBuffer_Access, FrameBuffer_Pool

Record NIC (tipo tagged limited, discriminantes Max_Observers e Buffer_Size):

\- addr : Address (próprio MAC, preenchido por init)

\- buffer : FrameBuffer_Pool(1..Buffer_Size) - pool estático

\- eng : E (Engine embutido)

\- Rx_Task : Receive_Data_Task (task embutida)

\- Stats : ethernet.Statistics (protected)

A NIC herda de NIC_Observed.Conditionally_Data_Observed(Max_Observers), ou seja, a própria NIC é um Observed que notifica observadores por ProtocolNumber.

Task Receive_Data_Task:

- \- Aceita o rendezvous Start(Ow: NIC_Access) para receber ponteiro para o dono (a NIC que a contém).

- \- Loop principal: chama Owner.eng.wait_for_packet(-1) (dorme até dado ou sinal de parada). Ao acordar, drena o socket em loop até recv<=0 (essencial no Edge-Triggered para não perder frames). Para cada frame:

- a. Ignora frames cujo MAC de origem é o próprio endereço da NIC (loopback de frames enviados pelo próprio processo).

- b. Aloca FrameBuffer do pool via alloc_rx.

- c. Registra recepção em Stats.On_Rx.

- d. Notifica observadores via Owner.Notify(prot, buf).

Métodos de gerenciamento de buffer:

- \- alloc(dst, prot, size): encontra slot livre no pool, preenche o cabeçalho Ethernet (dst MAC, src MAC, EtherType), retorna ponteiro.

- \- send(buf): extrai dst/prot do cabeçalho já embutido no buffer, chama eng.send, registra Stats.On_Tx se sucesso.

- \- free(buf): marca In_Use=False, zera Size, anula ponteiro.

- \- unmarshal(buf, src, dst, data): extrai MAC src, dst e payload do buffer.

- \- alloc_rx(len, data): aloca slot para dados recebidos da rede.

- \- Statistics: retorna snapshot atômico dos contadores.

- 2.5 relib.protocol (lib/specs/relib-protocol.ads, lib/src/relib-protocol.adb)

Camada de multiplexação lógica sobre a NIC física. Introduz o conceito de "Port" para distinguir endpoints dentro de um mesmo veículo.

- \- Port: range 0..65535, tamanho 16 bits

\- Address: record (Paddr: NIC.Address, Port_Num: Port)

- \- No_Address: (0,0), Broadcast: (FF:FF:FF:FF:FF:FF, 0)

## Tipos definidos:


Constante PROTO: EtherType 0x6767 (identificador proprietário do protocolo RELib - evita processar frames de outros protocolos)

## Instancia obslib com:

- \- Proto_Obslib : obslib(D => FrameBuffer_Access, C => Port)

- \- Proto_Observer : Proto_Obslib.Observer

- \- Proto_Observed : Proto_Obslib.Observed(Observer_Pkg => Proto_Observer)

Shared_Observed (variável global do pacote, equivalente a "static"): Proto_Observed.Conditionally_Data_Observed(Max_Observers) tabela compartilhada de observers por Port

Record Protocol (limited, herda de NIC_Observer):

- \- Nic: NIC_Device_Access (ponteiro para NIC alocada dinamicamente)

NIC_Device é um subtipo de NIC com discriminantes fixos (8, 16).

- \- Init: aloca NIC via "new", inicializa, registra a si mesmo como Observer da NIC para o EtherType PROTO.

- \- Close: remove-se como Observer da NIC, desaloca a NIC.

- \- Send(From, To, Payload): aloca buffer na NIC (para To.Paddr, PROTO), copia payload e chama NIC.send. MTU de 50 bytes (Header_Size=0 atual).

- \- Receive(Buf, From, Payload): desmarshaliza buffer recebido, extrai MAC de origem, libera o buffer.

- \- Attach(Obs, Addr): registra Observer no Shared_Observed para Port.

- \- Detach(Obs, Addr): remove Observer do Shared_Observed.

- \- Update(Condition, Data) [overriding NIC.Observer]: chamado pela NIC ao receber frame com EtherType=PROTO. Extrai Port de destino e chama Shared_Observed.Notify(Port, buf). Se nenhum observer aceitar, libera o buffer (evita leak de pool).

- \- Statistics: delega para NIC.Statistics.

## Métodos:

## 2.6 relib.communicator (lib/specs/relib-communicator.ads, lib/src/relib-communicator.adb)

Ponto final usado diretamente pelo código cliente. Abstrai toda a pilha abaixo em duas primitivas simples: Send e Receive (bloqueante).

Herda de Proto_Observer.Concurrent_Observer(Default_Capacity=8):

- \- É um Observer com fila bloqueante de FrameBuffer_Access

- \- Capacity=8: descarta o mais antigo se a fila lotar antes de Receive ser chamado

Record Communicator (private):

- \- Channel: Protocol_Access (Protocol alocado dinamicamente)

- \- Addr: relib.protocol.Address (endereço lógico próprio)

Métodos:


\- Init(Addr): aloca Protocol, inicializa, registra-se como Observer do Protocol para a porta em Addr via Protocol.Attach. - Close: desregistra-se do Protocol, libera Protocol. - Send(Msg): chama Channel.Send(Self.Addr, Broadcast, Msg.Data). O destino é sempre Broadcast - conforme requisito global do projeto. - Receive(Msg, From): chama Self.Updated (herdado de Concurrent_Observer, bloqueia até chegar um frame na fila), depois Channel.Receive para extrair payload e endereço de origem.

\- Statistics: delega para Channel.Statistics.

- 2.7 relib.message (lib/specs/relib-message.ads)

Tipo de mensagem trocado entre Communicators: - Message: record com campo Data: Storage_Array(0..29) (30 bytes de payload, tamanho

fixo, sem fragmentação)

- 2.8 rawsockets (lib/specs/rawsockets.ads)

Bindings POSIX para Ada, sem dependências externas: - Tipos: sockaddr_ll, ifreq, epoll_event (com Convention C e layout explícito via representation clause) - Constantes: AF_PACKET, SOCK_RAW, ETH_P_ALL, ETH_LOCAL_EXP1, SIOCGIFINDEX, O_ASYNC, O_NONBLOCK, EPOLLIN, EPOLLOUT, EPOLLERR, EPOLLET, EPOLL_CTL_ADD/MOD/DEL, EFD_CLOEXEC, EFD_NONBLOCK - Funções importadas de C: socket, bind, ioctl, recvfrom, sendto, close, fcntl, getpid,

epoll_create1, epoll_ctl, epoll_wait, eventfd, read, write

- 3. REQUISITOS DO PROJETO

- 3.1 REQUISITOS GLOBAIS

REQUISITO G1: Linguagem C++ com libc/POSIX nativo; linguagens de abstração

equivalente são aceitas.

SOLUÇÃO: O projeto foi implementado em Ada 2012 (GNAT). Todo acesso ao sistema operacional é feito via Interfaces.C e bindings próprios em rawsockets.ads, usando exatamente as mesmas chamadas POSIX que seriam usadas em C++ (socket, bind, ioctl, recvfrom, sendto, fcntl, epoll_*, eventfd). O nível de abstração é equivalente, não superior. A escolha por Ada é justificada na seção de arquitetura: tasking nativo, tipagem forte, e

nenhum framework de terceiros.

—


REQUISITO G2: Cada sistema autônomo (veículo) deve ser modelado como um macro-objeto associado a uma VM QEMU, com um processo por componente.

SOLUÇÃO: O Makefile contém os alvos up-vms e up-vm que iniciam VMs QEMU com -device virtio-net-pci e -netdev socket,id=net0,mcast=230.0.0.1:1234. Cada VM é uma instância isolada do binário compilado, rodando um kernel Linux real (bzImage) com acesso à interface de rede virtual. A VM é o macro-objeto do veículo (sensor, powertrain, ECU etc.).

—

REQUISITO G3: Cada componente do sistema autônomo deve ser modelado como um macro-objeto associado a um processo POSIX.

SOLUÇÃO: A arquitetura prevê que cada componente execute como um processo POSIX independente, comunicando-se com outros componentes via a API RELib. Na Etapa 1, cada processo cria seu próprio Communicator (e portanto sua própria NIC e Engine). O uso de PIDs como Protocol::Port (previsto para a Etapa 2 com IPC) reforça o mapeamento processo -> componente.

—

REQUISITO G4: A comunicação de rede se dará sempre a nível de broadcast físico (FF:FF:FF:FF:FF:FF), com colisão delimitada pela célula.

SOLUÇÃO: Em relib-communicator.adb, o método Send invoca explicitamente: Channel.Send(Self.Addr, relib.protocol.Broadcast, Msg.Data) onde Broadcast é a constante (Paddr => (others => 16#FF#), Port_Num => 0). O Engine, por sua vez, preenche o campo de destino MAC com FF:FF:FF:FF:FF:FF em todos os frames enviados. Não há unicast nem multicast no caminho de envio normal (toda filtragem acontece por software nas camadas superiores).

—

REQUISITO G5: API unificada para sistemas e componentes; mensagens <= MTU, sem fragmentação/remontagem.

SOLUÇÃO: A pilha relib oferece a mesma API (Communicator.Send/Receive) para qualquer agente, seja ele um "sistema" (VM) ou "componente" (processo). O tipo Message tem payload fixo de 30 bytes, e o MTU do Protocol é 50 bytes (ambos bem abaixo do MTU Ethernet (1500 bytes)), garantindo que nunca haja necessidade de fragmentação. A mesma API serve para comunicação inter-VM (Etapa 1) e futuramente inter-processo via IPC (Etapa 2).

—

REQUISITO G6: Eventos de recepção de pacotes devem ser imediatamente propagados às camadas superiores de forma assíncrona, sem rendezvous. O padrão Observer/Observed deve ser usado para gerenciar eventos.


SOLUÇÃO: A propagação de eventos segue o padrão Observer/Observed em todos os níveis da pilha:

- polling ativo). Ao despertar (evento EPOLLIN no raw socket), drena o socket em loop até EAGAIN e chama NIC.Notify por frame. 1. Engine -> NIC: a task Receive_Data_Task fica bloqueada em epoll_wait (sem

- (Conditional_Data_Observer), no contexto da Receive_Data_Task, sem qualquer transferência de controle (sem rendezvous). 2. NIC -> Protocol: NIC.Notify chama Protocol.Update de forma síncrona

- buf), que chama Communicator.Update (herdado de Concurrent_Observer), que insere o buffer na fila bloqueante via protected Push (operação não-bloqueante para o produtor). 3. Protocol -> Communicator: Protocol.Update chama Shared_Observed.Notify(Port,

- entry protegida Self.Updated (via protected Pop) e retorna quando a fila tem dado disponível. 4. Communicator (consumidor): o código cliente chama Receive, que bloqueia na

- não-bloqueante para o produtor. Apenas o consumidor (Communicator.Receive) bloqueia, e somente na fila protegida, sem rendezvous com a task de Rx. O caminho NIC->Protocol->Communicator.Update é inteiramente síncrono e

—

REQUISITO G8: Makefile executável via "make"; exibir latência média ao final da sequência

de testes.

SOLUÇÃO: O Makefile contém o alvo build-ada (gprbuild -P main.gpr) e os alvos de VM (up-vms, up-vm). O programa main.adb realiza 5 iterações de Send/Receive, mede o RTT de cada iteração com Ada.Real_Time.Clock, grava as latências em logs/latencias.log e exibe estatísticas de NIC (Tx_Packets, Tx_Bytes, Rx_Packets, Rx_Bytes) ao final. O script plot_latency.py lê o arquivo de log e gera o gráfico doc/latency_plot.png. A exibição automática da latência média no terminal ainda está pendente (o cálculo está no script Python, não na saída do make).

## 3.2 REQUISITOS DA ETAPA 1: Preparação do Cenário de Comunicação

REQUISITO E1.1: Implementar API mínima para comunicação VM-a-VM.

SOLUÇÃO: A API foi implementada com as quatro camadas (Engine, NIC, Protocol, Communicator). O ponto de entrada é relib.communicator.Communicator, que expõe Send(Message) e Receive(Message, From). O códigoem main.adb demonstra o uso completo: Comm.Init, Comm.Send(Tx_Msg), Comm.Receive(Rx_Msg, Sender_Port), Comm.Statistics, Comm.Close.

\---


REQUISITO E1.2: Comunicação via raw sockets (sem IP), representando frames Ethernet, usando a classe Engine.

SOLUÇÃO: relib.engine usa socket(AF_PACKET, SOCK_RAW, ETH_P_ALL) diretamente, sem nenhuma camada IP. Os frames são construídos manualmente no método Engine.send (6 bytes dst MAC, 6 bytes src MAC, 2 bytes EtherType, payload). O EtherType propriamente

registrado é 0x6767 (constante PROTO em relib-protocol.ads; 0x88B5 referenciado em rawsockets.ads como ETH_LOCAL_EXP1 é uma alternativa documentada). A interface de rede usada é "lo" (loopback local) para testes intra-host, facilmente trocável por "eth0" ou

"enp..." para comunicação entre VMs.

\---

REQUISITO E1.3: Pelo menos 5 VMs (veículos) e seus componentes (processos POSIX) comunicando-se pela rede virtual privada.

SOLUÇÃO: O Makefile sobe N VMs com "make up-vms amount=N" (padrão 5). A rede virtual usa multicast group 230.0.0.1:1234 (opção -netdev socket do QEMU com mcast=), que emula broadcast físico dentro da VLAN privada. Cada VM roda o mesmo binário, que cria um Communicator independente com seu próprio raw socket. A separação entre VMs é

garantida pelo QEMU, que implementa o switch virtual.

\---

REQUISITO E1.4: Mensagens são arrays brutos de bytes M = {.*}.

SOLUÇÃO: relib.message.Message encapsula um Storage_Array(0..29), que é exatamente um array de bytes Ada (equivalente a unsigned char[30] em C). O tipo Storage_Element é o byte do sistema. Não há overhead de header, serialização ou estruturação além do payload

bruto. A mensagem é o dado em si.

\---

REQUISITO E1.5: Endereçamento por MAC (NIC::Address); destino sempre broadcast (FF:FF:FF:FF:FF:FF).

SOLUÇÃO: A NIC lê seu próprio MAC do Engine (campo e_mac, preenchido durante open via ioctl/sockaddr_ll) no método init (self.addr := self.eng.e_mac). Todo envio passa por Protocol.Send, que usa To.Paddr como destino MAC na chamada NIC.alloc; e Communicator.Send sempre passa relib.protocol.Broadcast (Paddr => (others => 16#FF#)) como destino. A verificação de loopback na task Rx (src /= Owner.addr) descarta frames

que o próprio processo enviou e que chegam de volta pela interface de loopback.

4. CONSIDERAÇÕES DE IMPLEMENTAÇÃO

POOL DE BUFFERS SEM ALOCAÇÃO DINÂMICA NO CAMINHO CRÍTICO:


O pool de FrameBuffer na NIC (campo buffer: FrameBuffer_Pool(1..Buffer_Size)) é alocado estaticamente com o objeto NIC (Buffer_Size=16 por padrão). Alloc e alloc_rx percorrem o pool linearmente (O(Buffer_Size)). Isso garante tempo de alocação determinístico e ausência de fragmentação de heap no caminho de recepção/envio de frames (fundamental para sistemas de tempo real).

## FILTRO DE CONDIÇÃO TEMPORARIAMENTE DESATIVADO:

Em obslib-observed.adb, o método Notify da variante Conditionally_Data_Observed tem a condição de filtragem substituída por TRUE incondicional. Isso significa que todos os observers cadastrados recebem todos os frames, independentemente da condição. Esse bypass foi introduzido durante depuração e deve ser revertido para filtrar por ProtocolNumber antes da entrega final.

A implementação atual não usa o campo Port_Num do Protocol.Address de forma efetiva (sempre 0 tanto no From como no To). A extração de Port do frame está comentada ("Get_Port_Frame" e "Get_Port_Raw"). Para a Etapa 2 (IPC com PIDs como ports), esse mecanismo precisa ser implementado.

## PORTA FIXA EM ZERO:
