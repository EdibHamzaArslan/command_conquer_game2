# Single-player only, no lockstep-ready simulation

v1 is single-player only (player vs one AI), and we deliberately do not structure the simulation for deterministic lockstep networking (fixed-point math, input-only command streams, strict tick determinism). Designing for multiplayer now would slow a "light" v1 considerably; we accept that adding multiplayer later will likely mean reworking the simulation core rather than bolting networking on.
