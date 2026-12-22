# RELib — Reliable Communication Library for Critical Autonomous Systems

**A safety-oriented network stack for connected autonomous vehicles, written in Ada 2022 (GNAT).**

[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
![Language: Ada 2022](https://img.shields.io/badge/Language-Ada%202022-0000AA)
![Platform: Linux x86_64](https://img.shields.io/badge/Platform-Linux%20x86__64-lightgrey)
![Course: INE5424](https://img.shields.io/badge/UFSC-INE5424%20Sistemas%20Operacionais%20II-green)

---

## Overview

**RELib** is a reliable communication library for critical autonomous systems, built around the scenario of networked autonomous vehicles. Each vehicle is modeled as a QEMU virtual machine, and each vehicle component (sensor, powertrain, ECU, GPS receiver, etc.) is modeled as a POSIX process running inside that VM.

The library provides a **unified API** for all agents — whether they are entire autonomous systems (VMs) or components inside a single system (processes). The same `Send` / `Receive` pair works over either transport, and the transport is selected only at initialization time:

| Transport | Class | Scope |
|---|---|---|
| Ethernet (raw `AF_PACKET` sockets) | `NetEngine` | Inter-VM communication (vehicle ↔ vehicle) |
| Shared memory (System V IPC) | `IPCEngine` | Intra-VM communication (component ↔ component) |

On top of that, the library includes an asynchronous **PTP (IEEE 1588)** clock-synchronization mechanism backed by a custom Linux kernel module (`ptp.ko`) that exposes a logical clock through `/dev/ptp`.

The project was developed for **INE5424 — Operating Systems II (2026/2)** at the **Federal University of Santa Catarina (UFSC)**, by **Pedro Henrique Tesman** and **Thiago Seberino Pereira**.

---

## Project Story: Why Ada Instead of C++?

This is the part of the project we are most proud of, so it deserves its own section.

The course proposal specified **C++ using only the C Standard Library and the C++ Standard Library on native POSIX** (with a footnote explicitly allowing languages at an equivalent or lower level of platform abstraction). Our group made a deliberate, slightly unusual choice: **we implemented the entire project in Ada 2022 (GNAT)**.

The reasoning:

- **Safety-critical domain.** The project is about *critical autonomous systems* — vehicles, sensors, ECUs. Ada was designed from the ground up for exactly this domain: strong typing, range and discriminant checks, compile-time contracts, and a tasking model with `protected` objects that eliminates data races *by construction*.
- **Native concurrency.** Ada tasks and protected objects are language primitives — no dependency on `libpthread`, no manual mutex/semaphore bookkeeping for shared state. The compiler enforces that shared data is accessed through protected types.
- **The Observer/Observed pattern maps cleanly.** The asynchronous event model required by the proposal (synchronous and concurrent Observer/Observed variants, blocking `updated()` on a semaphore, condition-based notification) is expressed directly with Ada protected objects and tasking.
- **Direct POSIX access is still possible.** We wrote our own bindings (`rawsockets.ads`, `ipc.ads`) using `Interfaces.C`, at the same abstraction level as C/C++.

**Neither of us had any prior experience with Ada.** We learned the language while building the library — from the first raw-socket frame to the PTP kernel-module interface. That learning curve was one of the most interesting challenges of the project, and it paid off: the final codebase is compact, strongly typed, and race-free by construction rather than by convention.

### Delivery 3: Ada + GNAT's Automatic C Bindings

For the third delivery (temporal synchronization), a kernel module was required to encapsulate the logical clock adjusted by PTP. We wrote the **user-space driver in Ada**, calling into the kernel module's interface through **GNAT's automatic C bindings** (`pragma Import` / `Interfaces.C`). Interfacing a high-level, strongly typed language with a low-level kernel ABI — with no manual glue code — was another challenge we particularly enjoyed.

### Delivery 4: Out-of-Scope GPS Device Simulation, and an Early, Agreed Conclusion

In the fourth delivery (spatial synchronization), the original scope called for a kernel module exposing each VM's coordinates. We went **beyond the scope**: we implemented a **simulated GPS device using the QEMU API** and wrote a **driver to communicate with it** — a full device-simulation + driver exercise that was not originally required.

This decision, combined with the quality level we had demonstrated across the previous deliveries, led us to **agree with the instructor to conclude the project at Delivery 4** rather than continuing through all seven stages. The repository therefore contains the complete work for Deliveries 1–4, including the PTP synchronization tests (`t9_ptp_test`) and the GPS simulation module.

> **In short:** the proposal asked for C++, we chose Ada for its safety properties, learned it from scratch, wrote the kernel-module driver using GNAT's automatic C bindings, and closed the project one delivery early — by agreement with the instructor — after adding an out-of-scope QEMU-based GPS device simulation and driver.

---

## Architecture

The stack is organized in four layers, from lowest to highest:

```
Communicator   ← endpoint used by client code (blocks in Receive)
│   is a Concurrent_Observer<FrameBuffer_Access, Port>
▼
Protocol       ← multiplexes by Port; writes/reads the protocol header
│   is a Conditional_Data_Observer
▼
NIC            ← fixed pool of FrameBuffers; MAC address; Observer/Observed
│   uses internally
▼
Engine         ← abstract class with two concrete implementations:
│
├── NetEngine     (AF_PACKET raw socket, inter-VM communication)
└── IPCEngine     (System V shared memory, intra-VM communication)
```

All asynchronous interfaces between layers are managed by the generic `obslib` library, which implements the Observer/Observed pattern in two variants (synchronous and concurrent).

### Data Flow

```
┌───────────────────────── VM 1 ─────────────────────────┐     ┌───── VM 2 ─────┐
│                                                        │     │                │
│  Sensor ──(IPC)──▶ RCU ──(NetEngine)──────────────────▶ RCU ──(IPC)──▶ Sensor │
│                     ▲                                  │     │  │             │
│                     └──(IPC)── Powertrain              │     │  └── ...       │
└────────────────────────────────────────────────────────┘     └────────────────┘
```

---

## Repository Structure

```
.
├── lib/
│   ├── specs/              # Ada specifications (.ads)
│   │   ├── relib.ads                   # Root package
│   │   ├── relib-engine.ads            # Engine (abstract class)
│   │   ├── relib-engine-netengine.ads  # NetEngine (raw sockets)
│   │   ├── relib-engine-ipcengine.ads  # IPCEngine (shared memory)
│   │   ├── relib-nic.ads               # NIC (buffer pool, Rx task)
│   │   ├── relib-protocol.ads          # Protocol (Port multiplexing)
│   │   ├── relib-communicator.ads      # Communicator (public API)
│   │   ├── relib-ethernet.ads          # Ethernet types (MAC, Frame, etc.)
│   │   ├── relib-message.ads           # Message type (30-byte payload)
│   │   ├── obslib.ads                  # Observer/Observed (generic)
│   │   ├── obslib-observer.ads         # Observer (blocking queue)
│   │   ├── obslib-observed.ads         # Observed (observer table)
│   │   ├── rawsockets.ads              # POSIX bindings (sockets, epoll)
│   │   └── ipc.ads                     # System V IPC bindings
│   └── src/                # Ada implementations (.adb)
│       ├── relib-engine-netengine.adb
│       ├── relib-engine-ipcengine.adb
│       ├── relib-nic.adb
│       ├── relib-protocol.adb
│       ├── relib-communicator.adb
│       ├── obslib-observer.adb
│       └── obslib-observed.adb
├── vm/
│   ├── src/                # Test programs (t1..t7, t9)
│   │   ├── t1/             # MULTPING   — ping ring across 5 VMs
│   │   ├── t2/             # UNIQUEPING — single isolated ping (50 repetitions)
│   │   ├── t3/             # Functional IPC (3 processes)
│   │   ├── t4/             # RCU2RCU    — direct ping between 2 VMs
│   │   ├── t5/             # IPCPING    — 5 processes with latency measurement
│   │   ├── t6/             # CROSSVM    — cross-VM via RCU bridge
│   │   ├── t7/             # BCASTALL   — broadcast to all vehicles
│   │   ├── t8/             # Legacy PTP FSM tests
│   │   └── t9_ptp_test/    # Temporal synchronization (PTP Master/Slave daemon)
│   ├── kernel/             # Linux kernel (bzImage) for the VMs
│   │   └── modules/        # Kernel modules
│   │       ├── ptp.ko      # Logical clock via /dev/ptp device
│   │       └── src/        # Source of the ptp.ko module
│   └── disk/               # Disk image (rootfs.img)
├── scripts/
│   ├── install-app.sh      # Installs binary into the VM rootfs
│   ├── mocked gps module   # GPS device simulation (QEMU API)
│   ├── plot-latency.py     # Generates latency plots (boxplot, CDF, histogram)
│   └── requirements.txt    # Python dependencies (matplotlib)
├── doc/
│   ├── r1.md               # Delivery 1 report
│   ├── r2.md               # Delivery 2 report
│   ├── latency_boxplot.png # RTT boxplot per test
│   ├── latency_cdf.png     # RTT CDF per test
│   └── latency_hist.png    # RTT histograms per test
├── logs/                   # VM output logs (generated at runtime)
├── build/                  # Build artifacts
├── relib.gpr               # GNAT project (static library)
├── Makefile                # Build, test execution, and plot generation
└── LICENSE                 # GNU GPL v3
```

---

## Prerequisites

| Dependency | Description |
|---|---|
| GNAT (GCC Ada) | Ada 2022 compiler with `gprbuild` |
| QEMU (`qemu-system-x86_64`) | Emulator for the vehicle VMs |
| KVM | Hardware acceleration (`kvm` module loaded) |
| Python 3 + matplotlib | Latency plot generation |
| Linux x86_64 | Kernel with `AF_PACKET`, `epoll`, `eventfd`, System V IPC support |

### Installation

**Arch Linux**

```bash
sudo pacman -Syu qemu-full
yay -S gprbuild-bootstrap
yay -S xmlada
yay -S gprbuild
sudo pacman -S gcc-ada
```

**Gentoo Linux**

Add the `ada` flag to the system GCC and rebuild (slow, but works). For a quick test, downloading a prebuilt Adacore compiler and adding it to your local `PATH` is often more practical.

```bash
sudo emerge --ask --oneshot --changed-use sys-devel/gcc
sudo emerge --ask dev-ada/gprbuild
```

Add the `qemu_softmmu_targets_x86_64` flag to `app-emulation/qemu`:

```bash
sudo emerge -a qemu
```

**Fedora**

```bash
sudo dnf install @virtualization
sudo dnf install gcc-gnat gprbuild
```

**Other distributions**

Check your package manager. On Debian and derivatives, the packaged GNAT is too old and incompatible with the project. We recommend using [Alire](https://alire.ada.dev/) (`sudo apt install alire`) or downloading a recent compiler (preferably 16.x) directly from Adacore's GitHub and adding it to your local `PATH`.

---

## Usage

### Build and run everything

```bash
make
```

This command:

1. Cleans previous logs
2. Builds and runs tests `t1..t7` in sequence, each on 5 QEMU VMs
3. Generates latency plots in `doc/`

### Run a specific test

```bash
make run-one TEST=t1
```

### List available tests

```bash
make list-tests
```

### Generate plots only (after running tests)

```bash
make plot
```

### Manage VMs manually

```bash
make up-vms             # Start 5 VMs (default)
make up-vms NUM_VMS=3   # Start N VMs
make up-vm              # Start 1 interactive VM (nographic)
make stop-vms           # Stop all VMs
```

---

## Tests

### Inter-VM (NetEngine — Ethernet raw sockets)

| Test | Description | VMs |
|---|---|---|
| `t1` — MULTPING | Ping ring across VMs, 10 pings per round | 5 |
| `t2` — UNIQUEPING | Single ping per round, 50 ring repetitions | 5 |
| `t4` — RCU2RCU | Direct point-to-point ping between 2 VMs | 2 |

### Intra-VM (IPCEngine — shared memory)

| Test | Description | Processes |
|---|---|---|
| `t3` — Functional IPC | PING/PONG/DONE validation with 3 processes | 3 |
| `t5` — IPCPING | All-to-all with latency measurement | 5 |

### Integration (NetEngine + IPCEngine via RCU bridge)

| Test | Description | VMs × Processes |
|---|---|---|
| `t6` — CROSSVM | Sensor ↔ Sensor between 2 VMs via RCU bridge | 2 × 2 |
| `t7` — BCASTALL | Broadcast from VM 1 to all other 4 VMs | 5 × 2 |

### Temporal Synchronization (PTP IEEE 1588)

| Test | Description | VMs |
|---|---|---|
| `t9_ptp_test` | PTP handshake between Master and multiple Slaves, adjusting the OS logical clock (`/dev/ptp` module) | 5 |

---

## Latency Results

Measured with 5 QEMU VMs + KVM enabled (Linux x86_64 host):

| Tag | n | Mean (µs) | Median (µs) | p95 (µs) | p99 (µs) | Min (µs) | Max (µs) | σ (µs) |
|---|---|---|---|---|---|---|---|---|
| MULTPING | 50 | 54.9 | 16.0 | 224.5 | 284.1 | 10.0 | 312.0 | 82.0 |
| UNIQUEPING | 125 | 52.7 | 14.0 | 215.2 | 305.3 | 10.0 | 392.0 | 80.4 |
| RCU2RCU | 10 | 199.1 | 172.0 | 307.7 | 327.1 | 154.0 | 332.0 | 60.9 |
| IPCPING | 100 | 23282.7 | 23353.0 | 33850.0 | 35182.3 | 6117.0 | 35511.0 | 6915.3 |
| CROSSVM | 50 | 442.0 | 433.5 | 561.3 | 585.3 | 316.0 | 600.0 | 67.2 |
| BCASTALL | 200 | 1432.1 | 1553.5 | 2435.0 | 2532.5 | 362.0 | 2663.0 | 701.4 |

### Highlights

- **Pure inter-VM (MULTPING/UNIQUEPING):** medians of ~14–16 µs — the virtual QEMU network with multicast UDP is very efficient for Ethernet broadcast.
- **Intra-VM (IPCPING):** ~23 ms mean — cost of mutexing via System V semaphores and ring-buffer contention with 5 processes.
- **Cross-VM (CROSSVM):** ~433 µs median — includes 4 IPC crossings + 2 network crossings.
- **Full broadcast (BCASTALL):** ~1.5 ms median — broadcast to 4 VMs with collection of all 4 ACKs.

---

## API Example

```ada
with RELib.Communicator; use RELib.Communicator;
with RELib.Message;      use RELib.Message;
with RELib.Protocol;     use RELib.Protocol;

procedure Main is
   Comm       : Communicator;
   Tx_Msg     : Message;
   Rx_Msg     : Message;
   Sender     : RELib.Protocol.Address;
begin
   --  Initialize the communicator (creates Engine + NIC + Protocol internally)
   Comm.Init (Addr => (Paddr => (others => 0), Port_Num => 0));

   --  Send a message (broadcast)
   Tx_Msg.Data := (others => 16#42#);
   Comm.Send (Tx_Msg);

   --  Receive a message (blocking)
   Comm.Receive (Rx_Msg, Sender);

   --  Shut down
   Comm.Close;
end Main;
```

---

## Why Ada? (Technical Summary)

- **Native tasking:** tasks and protected objects are language primitives — no dependency on `libpthread`.
- **Strong typing:** discriminants, ranges, and contracts checked at compile time.
- **Safe concurrency:** the compiler requires shared objects to be protected types, eliminating data races by construction.
- **Direct POSIX access:** our own bindings (`rawsockets.ads`, `ipc.ads`) use `Interfaces.C` at the same abstraction level as C/C++.
- **Automatic C bindings:** GNAT's `pragma Import` let us write the user-space driver for the `ptp.ko` kernel module entirely in Ada.

---

## License

This project is distributed under the **GNU General Public License v3.0**. See [LICENSE](LICENSE) for details.

---

## Authors

- **Pedro Henrique Tesman** — [@Pedro-Tesman](https://github.com/Pedro-Tesman)
- **Thiago Seberino Pereira** — [@Thiaguuw](https://github.com/Thiaguuw)

Developed for **INE5424 — Operating Systems II (2026/2)**, Federal University of Santa Catarina (UFSC).
