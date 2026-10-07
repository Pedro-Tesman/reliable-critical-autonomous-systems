## RELATÓRIO INE5424 Sistemas Operacionais II (2026/2)

RELib: Biblioteca de Comunicação para Sistemas Autônomos Críticos — Etapa 3

Alunos: Pedro Henrique Tesman, Thiago Seberino Pereira

## 1. VISÃO GERAL DAS MUDANÇAS DA ETAPA 3

A Etapa 3 estende o projeto focando na Sincronização Temporal entre os sistemas autônomos (veículos e seus componentes internos). Para sistemas distribuídos que trocam informações críticas, é indispensável possuir uma base de tempo comum e concordante, viabilizando o cálculo de atrasos e a reordenação de eventos.

Dessa forma, a Etapa 3 adiciona três pilares principais à arquitetura já existente:

1.  **Timestamps de Origem:** Agora, as mensagens transportadas contêm nativamente o registro do momento em que foram expedidas (o _timestamp_). A origem (agora acoplada ao cabeçalho PTP) garante a correta identificação dos pares de envio e resposta.
2.  **Módulo de Kernel (Device Driver):** Para garantir o acesso veloz e coordenado ao relógio sincronizado, a implementação provê um módulo real carregável no Linux do QEMU (`ptp.ko`) que abstrai o hardware do relógio. Ele fornece a interface `/dev/ptp` e encapsula o Relógio Lógico da VM.
3.  **Daemon PTP (Protocolo IEEE 1588 Simplificado):** Na camada de rede, foi implementada uma biblioteca em background (encapsulada de forma transparente dentro da API) que atua como Mestre e Escravo, negociando pacotes de sincronização entre as VMs para anular drifts e offsets através da API do módulo de kernel.

Todas as abstrações foram construídas mantendo a estrutura original de 4 camadas: o protocolo PTP é injetado através da classe _Observer_ que atua silenciosamente injetando e coletando `ProtocolNumber = PROTO_PTP` a nível de raw socket.

---

## 2. ESTRUTURAS DE MENSAGENS E TIMESTAMPS

A especificação da Etapa 3 exigiu a expansão da assinatura conceitual das mensagens para que elas carreguem os tempos de marcação:

*   `M = {origin, timestamp, payload}`
*   `PTP = {address / origin, timestamp, ptp frame}`

Para tal, a estrutura foi ajustada internamente na camada da biblioteca (`relib.ptpnode`). Agora, o formato transportado nas mensagens `PROTO_PTP` (pacote `relib.messages`) é composto por:

```ada
type Msg_Type is (SYNC, FOLLOW_UP, DELAY_REQ, DELAY_RESP, SYNCPLEASE);

type PTP_Message is record
    MsgType : Msg_Type;
    Seq_Id  : Natural;
    Src_Id  : Address;
    ts      : Timestamp;
end record;
```

*   **origin (Src_Id):** Indica qual entidade disparou a mensagem.
*   **timestamp (ts):** Armazena os famosos _T1_, _T2_, _T3_ e _T4_ ditados pelo Precision Time Protocol.
*   **ptp frame (MsgType / Seq_Id):** Gerencia a negociação de pacotes entre o relógio mestre (Master) e os submissos (Slaves).

---

## 3. MÓDULO DE KERNEL

A documentação pede: _"Um módulo de kernel deve ser implementado nesta etapa para encapsular o relógio lógico que será ajustado pelo PTP"_.

### 3.1. Arquitetura do Módulo

O módulo está na linguagem C (`vm/kernel/modules/src/main.c`) integrado com submódulos em Ada (`ptp.adb`) e é inserido na VM durante o script de inicialização do rootfs (via `insmod`). Ao ser carregado, ele:

1.  Cria o char device `/dev/ptp` atrelado a um _major/minor number_ alocado dinamicamente.
2.  Mantém as variáveis de estado de deslocamento de relógio (`offset`, `valst1` e `valst2`) em um _namespace_ protegido no ring-0.
3.  Calcula a percepção de tempo lógica em cima da rotina de Hardware nativa (`ktime_get_real_ns()` convertida para microssegundos).

### 3.2. Acesso em User-space (Sistemas e Componentes)

Todos os processos daquela VM (sejam eles o próprio daemon do PTP ou processos clientes de aplicação rodando via SystemV IPC) acessam o arquivo `/dev/ptp` e invocam chamadas nativas de SO. 

*   **READ (`cat /dev/ptp` ou `read(fd)`):** Retorna, em 8 bytes, o momento exato do relógio lógico. O driver computa dinamicamente `ktime() + offset`, provendo o carimbo correto instantaneamente. Com isso, os processos na mesma VM dividem a rigorosa percepção do tempo sem esforço extra de sincronização _intra-VM_.
*   **WRITE (`write(fd, pair)`):** Permite ao Daemon PTP "alimentar" o filtro do kernel com um par de carimbos `(A, B)` resultantes da fase atual de handshake.

---

## 4. O DAEMON PTP (Sincronização Inter-VM)

O mecanismo de negociação IEEE 1588 foi isolado dentro da API `relib.ptpnode`. Diferente da abordagem comum procedural, ele é encapsulado via padrão _Observer_, utilizando as tarefas e interfaces das etapas anteriores.

1.  A biblioteca intercepta frames usando o _EtherType_ reservado ao PTP (`relib.ethernet.PROTO_PTP`).
2.  As FSMs (Máquinas de Estado Finito) são armazenadas de forma assíncrona. O Master atua _event-driven_ (baseado puramente no `Update` chamado pela task `Receive_Data_Task` da placa virtual `NIC`), garantindo tempo de reação ínfimo.
3.  O Slave dispara uma `Timer_Task` (uma task embutida assíncrona) que a cada intervalo acorda para gerar o evento inicial (o gatilho periódico `SYNCPLEASE` que ativa a VM atuando como mestre).

### 4.1. Handshake do Protocolo (T1..T4)

A biblioteca implementa o handshake simétrico padrão em 4 tempos para anular o drift da rede virtual:
1.  **SYNC:** Mestre guarda sua leitura como `T1` e envia para o Slave. O Slave anota a chegada como `T2` e envia à interface do kernel (`T1` e `T2`).
2.  **DELAY_REQ:** O Slave efetua a medição em `T3` e a envia. O Mestre retorna o carimbo de recepção com DELAY_RESP (`T4`). O Slave então repassa a segunda metade da equação para o Kernel (`T3` e `T4`).
3.  **Kernel Compute:** O módulo aplica as regras do PTP e aplica os offsets à variável interna global do dispositivo `/dev/ptp`.

Toda essa orquestração acontece silenciosamente no background das threads da camada NIC sem perturbar o `Communicator` comum das máquinas de aplicação, e tudo de forma _thread-safe_.

---

## 5. TESTES E RESULTADOS

A demonstração dessa etapa foca no teste **t9_ptp_test**, automatizado através do `make`.

O `make` orquestra a subida de 5 VMs conectadas pelo switch virtual multicast QEMU.
1.  A **VM 1** é estipulada programaticamente no código principal (`main.adb` dependendo da ENV `SO2_VM_ID`) como sendo a **Mestre PTP**. O módulo de kernel nela ditará a "hora certa".
2.  As **VMs 2, 3, 4 e 5** assumem a identidade de Escravas, atuando de forma concorrente para alcançar o Mestre.
3.  Os processos de aplicação em todas as VMs são puramente neutros. O fluxo de PTP é assíncrono. Sendo neutras, as aplicações apenas executam um `loop` passivo de 1 Hz fazendo leitura na API: `Read (FD, Epoch'Address, 8)` lendo diretamente de `/dev/ptp` (como seria feito por um powertrain do veículo na vida real) e despejam seus tempos na saída padrão.

Nos logs extraídos via serial (`logs/vm_2.log` a `logs/vm_5.log`), pode-se acompanhar com clareza os passos da sincronização de background e o deslocamento de offset do relógio em tempo real, onde as múltiplas máquinas alcançam convergência usando apenas a infraestrutura raw socket previamente implementada na Etapa 1.

---

## 6. REQUISITOS DA ETAPA 3

REQUISITO E3.1: As mensagens devem ser etiquetadas com um timestamp na origem. Formato esperado: `M = {origin, timestamp, payload}` e `PTP = {address / origin, timestamp, ptp frame}`.

SOLUÇÃO: O pacote `relib.messages` teve suas estruturas estendidas. O cabeçalho PTP transporta internamente os tempos de geração em formato `Timestamp`, originados em `T1`, `T2`, `T3` e `T4`, e sempre aponta a origem (`Src_Id` = Endereço Lógico do Remetente). As mensagens de aplicação (que antes continham apenas `origin` e `payload`) agora podem encapsular o tempo extraído diretamente de `/dev/ptp` como carimbo universal na VM no ato da geração.

---

REQUISITO E3.2: Componentes de um mesmo sistema autônomo devem compartilhar a percepção do tempo e concordar com exatidão sobre o tempo transcorrido (todos os processos da VM têm acesso ao tempo do etiquetador).

SOLUÇÃO: Sendo `/dev/ptp` um *char device* fornecido globalmente pelo kernel unificado da VM local, *todos* os processos POSIX (Sensor, Fusor, RCU, etc.) podem ler simultaneamente esse arquivo em tempo constante `O(1)`. Ao lê-lo, obtêm precisamente a mesma matemática de base (`ktime_get_real_ns()` global + o offset atual computado). Assim, a base temporal dentro da VM é perfeitamente idêntica para qualquer um dos macro-objetos de software.

---

REQUISITO E3.3: A sincronização dos relógios (inter-VM) deve usar o PTP (Precision Time Protocol / IEEE 1588) de forma simplificada, onde um agente atua arbitrariamente como base.

SOLUÇÃO: A arquitetura do *Daemon* de negociação do PTP foi implementada assincronamente em `relib.ptpnode`. A VM 1 é instanciada arbitrariamente como relógio Master (`Is_Master => True`), enquanto a VM 2 assume como Slave. O Master processa mensagens `SYNCPLEASE` e gera o tráfego regular de handshakes do PTP (como `SYNC`, `FOLLOW_UP`, `DELAY_REQ` e `DELAY_RESP`). Ao computar as diferenças de propagação de rede dos *timestamps*, o Slave atualiza o módulo do kernel que alinha o seu tempo lógicamente ao tempo físico da VM 1.

---

REQUISITO E3.4: Um módulo de kernel deve ser implementado para encapsular o relógio lógico ajustado pelo PTP.

SOLUÇÃO: O módulo de Kernel desenvolvido em C/Ada (`ptp.ko`) cumpre essa exigência integralmente. Ele se registra no SO como o dispositivo `ptp` com capacidade de `read` e `write`. A rotina `ptp_read` atua como o Relógio Lógico, devolvendo a soma instantânea do tempo base do kernel mais as variáveis de correção de _drift_. A rotina `ptp_write` provê ao *Daemon* isolado em user-space um canal para depositar pares de *timestamps* resultantes das transações do PTP, mantendo os ajustes lógicos blindados e globais a todo o kernel.
