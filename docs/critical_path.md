# Critical Path Analysis

This document describes the longest combinational path in the SARV core, which determines the maximum achievable clock frequency after synthesis and timing analysis.

The analysis is based on a post-synthesis netlist generated using **Yosys**, with timing estimation performed using **OpenSTA**.

---

## Overview

The current critical path originates from the Execute pipeline register and terminates at the Program Counter (PC) register.

This path passes through combinational logic responsible for generating the next PC value. It represents a feedback path from the Execute stage to the Fetch stage, where execution results influence subsequent instruction fetching.

---

## Combined Critical Path

**Execute Pipeline Register → Execute Logic → PC Selection / Update Logic → PC Register**

The path delay is determined by the combined propagation delay of the Execute-stage logic and the subsequent PC-generation and selection logic.

In particular, execution-dependent control-flow decisions can affect the next PC, making the path between these pipeline registers timing-critical.

---

## Critical Path Visualization Big Picture

<p align="center">
  <img src="assets/criticalPath.svg"
       alt="SARV Critical Path"
       width="900">
</p>

Detailed module-level design, datapath diagrams, and signal-level descriptions are available in the `docs/` directory.

---
