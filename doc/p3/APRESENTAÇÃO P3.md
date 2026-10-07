# Apresentação Entrega 3 - Sistemas Operacionais II

Abaixo está a proposta de conteúdo e os diagramas Mermaid para você montar os slides da **Apresentação P3**, seguindo exatamente a estrutura das suas apresentações anteriores (P1 e P2).

---

## Slide 1: Explicação das Features Adicionadas

**Título do Slide:** Novas Features: Sincronização Temporal

*   **PTP Simplificado (IEEE 1588):** Implementação do Precision Time Protocol operando assincronamente em background para manter as VMs no mesmo "fuso horário".
*   **Carimbo de Tempo (Timestamps):** O cabeçalho de todas as mensagens PTP agora carrega o tempo de geração (T1..T4), provendo unicidade e causalidade na rede.
*   **Relógio Lógico em Kernel Space:** Criação do módulo de Kernel Linux `ptp.ko` que encapsula o offset de tempo por meio de um driver de caractere (`/dev/ptp`).
*   **Transparência:** Para o desenvolvedor da aplicação final (sensores, fusor, RCU), basta ler `/dev/ptp` para obter a hora sincronizada globalmente, em complexidade O(1).

---

## Slide 2: Nova Arquitetura da Implementação

**Título do Slide:** Arquitetura do Relógio Lógico e PTP

*   **Separação de Privilégios (User-space vs Kernel-space):**
    *   **User-space (Daemon):** O pacote `relib.ptpnode` atua em background. Usa o *Observer* do raw socket para capturar apenas frames `PROTO_PTP`. Ele executa a FSM do Master ou Slave.
    *   **Kernel-space (Clock):** O driver `/dev/ptp` detém a variável de estado (`offset`). Computa de forma instantânea o tempo nativo do hardware somado ao offset atual.
*   **Acesso Global Intra-VM:** Como o `/dev/ptp` está no nível do Sistema Operacional, qualquer processo (não importando seu PID ou parentesco) na mesma VM que acessar esse arquivo terá a mesmíssima base temporal.
*   **Baixo Acoplamento:** A lógica de compensação de _drift_ não "suja" o *Communicator* regular da aplicação.

---

## Slide 3: Arquitetura e Diagrama (Testes t8 e t9)

**Título do Slide:** Arquitetura de Testes: Sincronização PTP (t8 e t9)

*   **Mede a convergência e o Handshake** da rede externa entre 5 VMs ativas concorrentemente.
*   **VM 1 (Master):** Totalmente passiva e _event-driven_, apenas responde aos estímulos em broadcast.
*   **VMs 2 a 5 (Slaves):** Disparam _Timer_Tasks_ periódicas de correção e sincronizam concorrentemente.

*(Copie e cole o diagrama abaixo na sua ferramenta de slides ou visualizador Markdown para gerar a imagem do diagrama de sequência)*

```mermaid
sequenceDiagram
    autonumber
    participant App_M as Aplicação Master (VM 1)
    participant K_M as Kernel Master (/dev/ptp)
    participant Net_M as Daemon Master (NIC)
    
    participant Net_S as Daemon Slave (VM N)
    participant K_S as Kernel Slave (/dev/ptp)
    participant App_S as Aplicação Slave (VM N)

    Note over App_S, App_M: Aplicações apenas fazem Read() no Kernel a 1Hz
    
    rect rgb(200, 220, 240)
        Note over Net_S, Net_M: Início do Handshake PTP
        Net_S->>Net_M: SYNCPLEASE (Broadcast)
        
        Net_M->>K_M: Read Clock (T1)
        Net_M->>Net_S: SYNC + ts: T1
        
        Net_S->>K_S: Read Clock (T2)
        Net_S->>K_S: Write Pair (T1, T2)
    end
    
    rect rgb(240, 220, 200)
        Net_S->>K_S: Read Clock (T3)
        Net_S->>Net_M: DELAY_REQ + ts: T3
        
        Net_M->>K_M: Read Clock (T4)
        Net_M->>Net_S: DELAY_RESP + ts: T4
        
        Net_S->>K_S: Write Pair (T3, T4)
        Note over K_S: Kernel calcula (T2-T1) - (T4-T3) e aplica o Offset!
    end

    App_S->>K_S: read() a cada 1 segundo
    K_S-->>App_S: Tempo Sincronizado Globalmente!
```

---

## Slide 4: Resultados Obtidos

**Título do Slide:** Resultados e Convergência

*   **Eficiência de Convergência:** O offset da VM Escrava corrige a diferença absoluta de hardware instantaneamente no nível do Kernel, logo após o cálculo em `ptp_write`. 
*   **Ausência de Polling em User-Space:** Como os cálculos moram em `ptp.ko`, não há overhead de CPU para a VM manter seus processos sincronizados.
*   **Comprovação via Logs (t9):**
    *   *Antes da sincronização:* Os processos leem `/dev/ptp` exibindo o clock natural defasado do host.
    *   *Durante a FSM:* As tarefas de `DELAY_REQ` / `DELAY_RESP` reportam o delay capturado (ex: _Delay: 145_).
    *   *Pós-Handshake:* A linha `[CLOCK] Offset sincronizado via driver` certifica a correção, e a próxima leitura feita por `App VM 2` já exibe a base de tempo perfeitamente equiparada à da `VM 1`.
