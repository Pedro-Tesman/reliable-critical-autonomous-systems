## RELATÓRIO INE5424 Sistemas Operacionais II (2026/2)

RELib: Biblioteca de Comunicação para Sistemas Autônomos Críticos — Etapa 2

Alunos: Pedro Henrique Tesman, Thiago Seberino Pereira

## 1. VISÃO GERAL DAS MUDANÇAS DA ETAPA 2

A Etapa 1 estabeleceu a comunicação entre VMs (veículos autônomos) via raw sockets Ethernet, usando a classe `NetEngine` como meio físico. A Etapa 2 estende a API para suportar dois novos requisitos:

1. **Comunicação entre componentes de um mesmo sistema autônomo** (processos dentro da mesma VM) através de uma nova Engine baseada em memória compartilhada System V.

2. **Mensagens com informação de origem** (`M = {origin, payload}`), de forma que o receptor possa identificar o remetente e responder.

A pilha de comunicação mantém a mesma arquitetura de 4 camadas da Etapa 1, mas agora suporta duas implementações polimórficas da classe Engine:

```
Communicator <-- ponto final usado pelo código cliente
    |
    v
Protocol     <-- multiplexa por Port; Observer/Observed
    |
    v
NIC          <-- pool de buffers; task Rx; Observer/Observed
    |
    v
Engine       <-- classe abstrata com duas implementações concretas:
    |
    +--- NetEngine    (raw socket AF_PACKET, comunicação inter-VM)
    +--- IPCEngine    (memória compartilhada System V, comunicação intra-VM)
```

A diferenciação entre comunicação interna e externa é confinada inteiramente à classe Engine, conforme exigido pelo enunciado. O Communicator, o Protocol e a NIC são agnósticos ao meio de transporte: a mesma API (`Comm.Send` / `Comm.Receive`) funciona sobre rede Ethernet ou sobre memória compartilhada.

## 2. IPCEngine — NOVA ENGINE PARA COMUNICAÇÃO LOCAL

### 2.1 Arquitetura do Meio Compartilhado

A IPCEngine (lib/specs/relib-engine-ipcengine.ads, lib/src/relib-engine-ipcengine.adb) implementa um barramento local em memória compartilhada usando primitivas System V IPC. O design é um anel circular (ring buffer) produtor-consumidor, acessível por todos os processos da VM.

Recursos System V utilizados:

- **shmget / shmat**: criação e mapeamento do segmento de memória compartilhada que contém o anel circular.
- **semget / semop / semctl**: semáforos para exclusão mútua no acesso ao anel (Sem_Ring) e na fase de registro de processos (Sem_Reg).
- **msgget / msgsnd / msgrcv**: filas de mensagens para o protocolo de anúncio (rendezvous) durante a inicialização.
- **eventfd + epoll**: notificação de novo frame sem polling ativo (idêntico ao mecanismo da NetEngine).
- **pidfd_open / pidfd_getfd** (syscalls 434/438): duplicação de file descriptors entre processos para compartilhar eventfds sem herança por fork.

### 2.2 Estruturas de Dados na Memória Compartilhada

O segmento compartilhado mapeia um record `Ring` com layout C:

```ada
type Header is record
    magic : Unsigned_32;    --  "RELB" (0x52454C42), sinaliza inicialização
    n_reg : Unsigned_32;    --  quantos processos já reclamaram um ID
    w_seq : Unsigned_64;    --  próximo número de sequência a ser produzido
end record;

type Slot is record
    seq        : Unsigned_64;       --  número de sequência do frame
    origin_pid : int;               --  PID do processo remetente
    origin_mac : MAC;               --  MAC lógico do remetente
    len        : Unsigned_32;       --  tamanho do frame em bytes
    frame      : Storage_Array (0 .. Frame_Max - 1);  --  frame completo
end record;

type Ring is record
    hdr   : Header;
    slots : Slot_Array;  --  256 slots (npos = 256)
end record;
```

O anel comporta até 256 frames simultâneos. Cada processo mantém um cursor de leitura independente (`r_seq`). Se um consumidor lento for ultrapassado pelo produtor (lap), ele se ressincroniza com o slot mais antigo vivo — comportamento análogo ao de uma NIC real que descarta frames quando o buffer Rx está cheio.

### 2.3 Inicialização e Rendezvous (open)

A inicialização da IPCEngine segue uma sequência cuidadosa para garantir que nenhum frame seja perdido:

1. **Criação do segmento**: o primeiro processo cria o segmento (IPC_CREAT | IPC_EXCL); os demais apenas se conectam (IPC_CREAT).
2. **Magic word**: o criador zera o anel e grava `magic = 0x52454C42`; os demais aguardam em busy-wait até o magic aparecer.
3. **Registro atômico**: cada processo adquire o semáforo Sem_Reg, incrementa `n_reg` para obter seu ID (1..N), e libera o semáforo.
4. **Cursor de leitura**: cada processo inicializa `r_seq := w_seq`, garantindo que só verá frames produzidos após a sua chegada.
5. **Anúncio via message queues**: cada processo envia seu `(id, pid, eventfd)` para as filas dos outros N-1 processos, e bloqueia lendo N-1 anúncios de sua própria fila. Esse é o rendezvous: `open` só retorna quando todos os N processos se anunciaram.
6. **Duplicação de eventfds via pidfd**: usando as syscalls `pidfd_open(pid)` e `pidfd_getfd(pidfd, efd)`, cada processo obtém um file descriptor local que aponta para o eventfd do peer. Isso permite notificar qualquer processo diretamente, sem passar pelo kernel IPC a cada frame.

### 2.4 Envio (send)

1. Monta um frame Ethernet completo (dst MAC, src MAC, EtherType, payload) — formato idêntico ao da NetEngine para manter a compatibilidade da pilha.
2. Adquire o semáforo Sem_Ring.
3. Grava o frame no slot `w_seq mod npos`, com o MAC de origem do processo e o PID.
4. Incrementa `w_seq`.
5. Libera o semáforo.
6. Notifica **todos** os processos (incluindo a si mesmo) escrevendo 1 em cada eventfd. O barramento é um bus: assim como numa rede Ethernet, o próprio remetente recebe o frame de volta (e a NIC o descarta pelo filtro de loopback).

### 2.5 Recepção (recv)

1. Adquire o semáforo Sem_Ring.
2. Compara `r_seq` com `w_seq`. Se `w_seq - r_seq > npos`, o consumidor foi ultrapassado e se ressincroniza.
3. Copia o frame do slot `r_seq mod npos`, extrai o `origin_mac` como endereço de origem.
4. Incrementa `r_seq`.
5. Libera o semáforo.

### 2.6 Encerramento (stop)

- Escreve 1 no `stop_fd` (eventfd local), acordando a task Rx com `isUp = False`.
- Marca o segmento de memória compartilhada para remoção (`shmctl IPC_RMID`), liberando as chaves para a próxima execução.
- Remove as filas de mensagens (msgctl IPC_RMID).
- O conjunto de semáforos NÃO é removido: um peer ainda drenando a fila receberia EIDRM. O `SEM_UNDO` mantém os semáforos balanceados para reutilização.

### 2.7 Endereçamento Local — MAC Lógico

Cada processo na IPCEngine recebe um MAC address lógico gerado pela função `Mac_Of(id, pid)`:

```ada
function Mac_Of (id : int; pid : int) return MAC is
begin
    return (16#02#,                              --  Locally Administered Unicast
            Storage_Element (id mod 256),        --  ID do processo no anel
            Storage_Element (Shift_Right (P, 24) and 16#FF#),
            Storage_Element (Shift_Right (P, 16) and 16#FF#),
            Storage_Element (Shift_Right (P, 8) and 16#FF#),
            Storage_Element (P and 16#FF#));
end Mac_Of;
```

O byte `0x02` marca o endereço como Locally Administered (bit U/L = 1, bit I/G = 0), evitando colisão com MACs reais da placa de rede da VM. O ID e o PID combinados garantem unicidade dentro da VM.

## 3. MENSAGENS COM ORIGEM — M = {origin, payload}

### 3.1 Origin na Camada de Transporte

O requisito `M = {origin, payload}` é atendido em dois níveis complementares:

**Na Engine (camada física):** Cada frame carrega o MAC do remetente nos bytes 6–11 do cabeçalho Ethernet, preenchido automaticamente pela Engine durante o envio. Na NetEngine, é o MAC real da placa de rede (lido via `ioctl SIOCGIFHWADDR`). Na IPCEngine, é o MAC lógico `Mac_Of(id, pid)`.

Na recepção, o campo `from` é preenchido a partir do frame:
- Na NetEngine: `relib-engine-netengine.adb`, método `recv`, linhas 176–178: extrai bytes 6–11 do frame como `from`.
- Na IPCEngine: `relib-engine-ipcengine.adb`, método `recv`, linha 455: `from := R.slots(idx).origin_mac`.

**Na pilha Protocol/Communicator:** O método `Protocol.Receive` extrai o MAC de origem do buffer e o empacota como `From := (Paddr => Src, Port_Num => 0)`. O `Communicator.Receive` repassa esse endereço ao chamador, completando o requisito.

### 3.2 Origin na Camada de Aplicação (Payload)

Para suportar o roteamento entre componentes de VMs distintas (onde o MAC sozinho não é suficiente para identificar o veículo de origem), os programas de teste da Etapa 2 estruturam os primeiros bytes do payload como um mini-cabeçalho de aplicação:

```ada
Off_Kind : constant Storage_Offset := 0;  --  tipo da mensagem (PING/PONG/DATA/ACK/DONE)
Off_Src  : constant Storage_Offset := 1;  --  quem enviou (ID lógico: VM_ID ou Process_ID)
Off_Dst  : constant Storage_Offset := 2;  --  para quem (0 = broadcast)
```

Essa convenção é usada nos testes t3–t7 e permite que o código da aplicação (particularmente a lógica de bridge da RCU) inspecione `Msg.Data(Off_Src)` para saber de qual entidade a mensagem se originou, viabilizando a resposta.

## 4. BINDINGS POSIX ADICIONADOS (ipc.ads)

Para a Etapa 2, foi criado o pacote `ipc.ads` com bindings Ada para as primitivas System V IPC:

- **Memória compartilhada**: `shmget`, `shmat`, `shmdt`, `shmctl`
- **Semáforos**: `semget`, `semop`, `semctl` (com struct `sembuf`, `semid_ds`, `semun`)
- **Filas de mensagens**: `msgget`, `msgsnd`, `msgrcv`, `msgctl` (com struct `msgbuf`, `msqid_ds`)
- **Utilitários**: `ftok` (geração de chaves IPC a partir de pathname + proj_id)
- **Constantes**: `IPC_CREAT`, `IPC_EXCL`, `IPC_RMID`, `SEM_UNDO`, etc.

Todos os tipos usam `pragma Convention (C)` para layout compatível com a ABI do kernel Linux x86_64.

## 5. BATERIA DE TESTES

A Etapa 2 introduz 7 testes automatizados, todos acionáveis via `make` (alvo `run-all`). Os testes exercitam progressivamente os cenários de comunicação exigidos pelo enunciado.

### 5.1 Testes de Comunicação Inter-VM (NetEngine)

**t1 — MULTPING (Anel de Múltiplos Pings)**

Cinco VMs se organizam em anel. Em cada rodada, uma VM atua como Cliente e a seguinte no anel como Servidor (echo). O Cliente envia 10 pings consecutivos (após 3 de warm-up), medindo o RTT de cada um. As demais VMs aguardam passivamente. A sincronização entre rodadas usa um relógio TDMA baseado em `Ada.Real_Time.Clock` com `delay until`, eliminando delays absolutos que causariam dessincronização. Tag de log: `[DEBUG_MULTPING]`.

**t2 — UNIQUEPING (Ping Único Isolado)**

Estrutura idêntica ao t1, porém cada rodada do anel envia apenas 1 ping. Para compensar a amostragem, o anel completo é repetido 50 vezes (`N_Rings = 50`), gerando 250 amostras com máximo isolamento térmico entre cada medição. Tag de log: `[DEBUG_UNIQUEPING]`.

**t4 — RCU2RCU (Ping direto RCU ↔ RCU)**

Apenas VM 1 (Cliente) e VM 2 (Servidor) participam. A VM 1 envia 10 pings diretos para a VM 2 e mede o RTT. Teste de baseline para comunicação ponto-a-ponto pela rede, sem intermediários IPC. Tag de log: `[DEBUG_RCU2RCU]`.

### 5.2 Testes de Comunicação Intra-VM (IPCEngine)

**t3 — IPC Funcional (3 processos)**

Teste de validação funcional da IPCEngine com 3 processos (`N = 3`). Cada processo envia um PING broadcast, espera os N-1 PONGs endereçados a si, e sinaliza DONE. Sem medição de latência; verifica a corretude do barramento de memória compartilhada, do rendezvous por message queues e do protocolo PING/PONG/DONE. Não emite tags de debug.

**t5 — IPCPING (5 processos com latência)**

Versão instrumentada do t3 com 5 processos (`N = 5`). Cada processo mede o RTT entre o envio do PING e o recebimento de cada PONG. Exercita o cenário completo de comunicação all-to-all dentro de uma VM. Tag de log: `[DEBUG_IPCPING]`.

### 5.3 Testes de Integração — Bridge RCU (NetEngine + IPCEngine)

**t6 — CROSSVM (Cross-VM via Bridge RCU)**

Testa a comunicação entre componentes de VMs distintas. Apenas VM 1 e VM 2 participam. Cada VM executa 2 processos via `fork`:

- **Processo pai (RCU)**: inicializa ambas as Engines (`Net_Comm` e `IPC_Comm`) e atua como roteador bidirecional. Duas tasks concorrentes (`Worker_1` e `Worker_2`) monitoram cada interface:
  - Worker_1 (Net → IPC): recebe frames da rede; se `Dst = VM_ID`, encaminha para o barramento IPC local.
  - Worker_2 (IPC → Net): recebe frames do barramento IPC local; se `Dst ≠ VM_ID`, encaminha para a rede.

- **Processo filho (Sensor)**: inicializa apenas `IPC_Comm`. O Sensor da VM 1 envia 50 mensagens Kind_Data com destino VM 2. O Sensor da VM 2 responde com Kind_Ack. O RTT é medido do Sensor 1 ao recebimento do Ack.

Caminho completo de um ping: `Sensor1 →(IPC)→ RCU1 →(Net)→ RCU2 →(IPC)→ Sensor2 →(IPC)→ RCU2 →(Net)→ RCU1 →(IPC)→ Sensor1`.

Tag de log: `[DEBUG_CROSSVM]`.

**t7 — BCASTALL (Broadcast para Todos os Veículos)**

Testa a comunicação de um componente com todos os componentes de todos os outros veículos. As 5 VMs participam, cada uma com 2 processos (RCU + Sensor). O Sensor da VM 1 envia 50 mensagens Kind_Data com destino broadcast (`Dst = 0`). O frame atravessa: `Sensor1 →(IPC)→ RCU1 →(Net broadcast)→ RCU2..5 →(IPC)→ Sensor2..5`. Cada Sensor receptor responde com um Ack unicast que percorre o caminho inverso. O Sensor 1 mede o RTT até receber os 4 Acks de cada iteração, gerando 200 amostras (50 × 4). Tag de log: `[DEBUG_BCASTALL]`.

### 5.4 Automação e Plots

O Makefile executa a bateria completa com:

```bash
make          # equivale a: make clean-logs && make run-all && make plot
```

Cada teste é compilado (`gprbuild`), instalado no rootfs da VM (`scripts/install-app.sh`), e executado em 5 VMs QEMU com timeout de 15 segundos. Após a execução de todos os testes, o script `scripts/plot-latency.py` lê os logs de todas as VMs, extrai as linhas `[DEBUG_*]`, agrupa por tag e gera:

- `doc/latency_boxplot.png` — Boxplot de RTT por tag
- `doc/latency_cdf.png` — CDF (Função de Distribuição Acumulada) de RTT por tag
- `doc/latency_hist.png` — Histogramas de RTT por tag

O script também imprime no terminal uma tabela de estatísticas com: n, média, média aparada (10%), mediana (p50), p95, p99, mínimo, máximo e desvio padrão.

## 6. RESULTADOS DE LATÊNCIA

Resultados obtidos na última execução (5 VMs QEMU com KVM habilitado, host Linux x86_64):

```
----------------------------------------------------------------------------------------
         tag     n      mean       p50       p95       p99       min       max     stdev
----------------------------------------------------------------------------------------
    BCASTALL   200    1432.1    1553.5    2435.0    2532.5     362.0    2663.0     701.4
     CROSSVM    50     442.0     433.5     561.3     585.3     316.0     600.0      67.2
     IPCPING   100   23282.7   23353.0   33850.0   35182.3    6117.0   35511.0    6915.3
    MULTPING    50      54.9      16.0     224.5     284.1      10.0     312.0      82.0
     RCU2RCU    10     199.1     172.0     307.7     327.1     154.0     332.0      60.9
  UNIQUEPING   125      52.7      14.0     215.2     305.3      10.0     392.0      80.4
----------------------------------------------------------------------------------------
(valores em microsegundos)
```

### 6.1 Análise dos Resultados

**Comunicação Inter-VM pura (NetEngine):**
- MULTPING e UNIQUEPING apresentam medianas na faixa de 14–16 µs, demonstrando que a rede virtual QEMU com multicast UDP é extremamente eficiente para broadcast Ethernet puro.
- RCU2RCU, com mediana de 172 µs, é ligeiramente mais alto por usar o mesmo anel de sincronização dos testes maiores.

**Comunicação Intra-VM pura (IPCEngine):**
- IPCPING apresenta latência significativamente maior (~23 ms de média), o que é esperado: o barramento de memória compartilhada requer mutexação via semáforos System V e a propagação é feita com epoll/eventfd no espaço de usuário. Além disso, o teste de 5 processos gera contenção no anel, e o RTT inclui o tempo que a mensagem demora para ser re-broadcastada por cada peer (o PONG também é broadcast).

**Comunicação Cross-VM via Bridge (NetEngine + IPCEngine):**
- CROSSVM (mediana 433 µs) reflete o custo de 4 travessias IPC (Sensor→RCU e RCU→Sensor em cada extremidade) mais 2 travessias de rede.
- BCASTALL (mediana 1553 µs) é naturalmente mais alto: cada iteração envolve um broadcast de rede para 4 VMs e a coleta de 4 Acks que percorrem o caminho completo.

## 7. REQUISITOS DA ETAPA 2

REQUISITO E2.1: Estender a API para suportar comunicação entre componentes de um mesmo sistema autônomo (inter-processo), usando a mesma classe Engine.

SOLUÇÃO: A classe abstrata `Engine` (relib-engine.ads) foi mantida intacta. A nova `IPCEngine` herda de `Engine` e implementa os métodos `open`, `stop`, `send`, `recv`, `wait_for_packet` e `get_mac`. O Communicator, Protocol e NIC não foram alterados: basta injetar `My_IPC_Eng'Unchecked_Access` em vez de `My_Net_Eng'Unchecked_Access` durante `Comm.Init` para trocar de meio de transporte. A diferenciação é inteiramente confinada à Engine, conforme exigido.

---

REQUISITO E2.2: A Engine IPC deve usar memória compartilhada em modelo Produtor × Consumidor no contexto de IPCs System V.

SOLUÇÃO: A IPCEngine usa `shmget`/`shmat` para criar e mapear um segmento de memória compartilhada contendo um ring buffer de 256 slots. A produção é protegida por semáforos System V (`semget`/`semop` com `SEM_UNDO`). A sinalização de novos frames usa `eventfd` + `epoll`, evitando polling. O rendezvous inicial usa filas de mensagens System V (`msgget`/`msgsnd`/`msgrcv`) para anúncio de PIDs e eventfds.

---

REQUISITO E2.3: Endereços lógicos (Protocol::Address) devem ser únicos para multiplexação.

SOLUÇÃO: Os endereços lógicos são compostos por `(Paddr: MAC, Port_Num: Port)`. Na IPCEngine, o `Paddr` é gerado pela função `Mac_Of(id, pid)`, que combina o ID do processo no anel com o PID do Linux usando o prefixo `0x02` (Locally Administered Unicast). Na NetEngine, o `Paddr` é o MAC real da placa de rede (obtido via `ioctl SIOCGIFHWADDR`). A combinação `(MAC, Port)` é globalmente única: MACs são únicos por VM/processo, e Ports diferenciam sessões dentro de um mesmo processo.

---

REQUISITO E2.4: As mensagens devem incluir informações de origem para que possam ser respondidas: `M = {origin, payload}`.

SOLUÇÃO: A origem é incluída em dois níveis. Na camada de transporte, o MAC do remetente é embutido no cabeçalho Ethernet do frame (bytes 6–11), tanto na NetEngine (MAC físico) quanto na IPCEngine (MAC lógico `Mac_Of`). Na camada de aplicação (testes t3–t7), os primeiros bytes do payload contêm o ID lógico do remetente (`Off_Src = 1`), permitindo que a lógica de bridge das RCUs identifique a VM de origem e roteie as respostas adequadamente. O receptor acessa a origem via o parâmetro `From` de `Communicator.Receive`.

---

REQUISITO E2.5: Testes devem demonstrar comunicação entre componentes de pelo menos 5 veículos.

SOLUÇÃO: Os testes t1, t2 e t7 exercitam 5 VMs simultaneamente. O t7 (BCASTALL) demonstra o cenário mais complexo: o Sensor da VM 1 comunica com os Sensores de todas as outras 4 VMs, atravessando pontes RCU com ambas as Engines (IPC + Rede) ativas em cada veículo.

---

REQUISITO G8: Makefile executável via "make"; exibir latência média ao final da sequência de testes.

SOLUÇÃO: O comando `make` executa os 7 testes em sequência e gera automaticamente gráficos de latência (boxplot, CDF, histograma) e uma tabela de estatísticas no terminal com média, mediana, percentis e desvio padrão para cada tag de teste. Os gráficos são salvos na pasta `doc/`.

## 8. CONSIDERAÇÕES DE IMPLEMENTAÇÃO

### FORK ANTES DE INIT

Nos testes t3, t5, t6 e t7, o `fork()` é chamado **antes** de `Comm.Init`. Isso é crítico porque: (a) o buffer do `Text_IO` seria duplicado nos filhos, corrompendo a saída; (b) a task `Receive_Data_Task` (criada durante `Init`) não pode ser seguramente forkada em Ada; (c) os semáforos e a memória compartilhada devem ser criados após o fork para que cada processo tenha seu próprio ID no anel.

### NPROC COMO VARIÁVEL DE INSTÂNCIA

O campo `nproc` da IPCEngine é uma variável de instância (não uma constante global), parametrizável por cada teste. Os testes t3 e t5 usam `nproc = N` (3 e 5 respectivamente), enquanto t6 e t7 usam `nproc = 2` (RCU + Sensor na mesma VM).

### SINCRONIZAÇÃO TDMA NOS TESTES DE ANEL

Os testes t1 e t2 usam sincronização baseada em relógio absoluto (`Ada.Real_Time.Clock` + `delay until`) em vez de delays relativos. Isso garante que todas as 5 VMs iniciem cada rodada no mesmo instante, eliminando latências espúrias causadas por VMs espectadoras que dormiam mais do que o necessário.

### ROTEAMENTO NA CAMADA DE APLICAÇÃO

A lógica de bridge (roteamento entre IPC e Rede) é implementada na aplicação (testes t6/t7), não na biblioteca `relib`. A RCU usa duas tasks concorrentes (Worker_1 e Worker_2) para monitorar cada interface e roteia baseando-se nos campos `Off_Src` e `Off_Dst` do payload. Essa decisão respeita o princípio de que a `relib` é uma biblioteca de transporte genérica, sem lógica de roteamento embutida.
