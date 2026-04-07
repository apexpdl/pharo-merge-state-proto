# Merge State Prototype

Prototype for multi-state abstract interpretation at control flow merge points. Tests three reconciliation strategies with a cost model.

## What it does

Simulates what would happen if the Pharo VM's JIT compiler maintained multiple abstract states at merge points instead of flushing everything. Compares three strategies:

- **FlushAll**: Current Cogit behavior. All registers emptied at merge. Baseline.
- **Intersect**: Keep a register only if ALL incoming branches agree on its value. Spill conflicts.
- **PhiInsert**: At conflicting registers, insert phi-like markers instead of spilling. Register stays allocated.

Includes a cost model: spills cost 4 (memory store), phi resolutions cost 2 (conditional move), register moves cost 1.

## Usage

```smalltalk
interp := MsAbstractInterpreter new.
interp registers: 4.
interp pattern: MsBytecodePattern ifTrueIfFalse.
interp reportAllStrategies.
```

Output:

```
=== Merge Strategy Comparison (4 registers) ===
Strategy       | Cost | Spills | Phis | Utilization
---------------+------+--------+------+------------
FlushAll       | 8    | 2      | 0    | 0.0%
Intersect      | 4    | 1      | 0    | 25.0%
PhiInsert      | 2    | 0      | 1    | 50.0%
```

## Bytecode patterns included

- `ifTrueIfFalse` - simple two-way branch
- `whileTrue` - loop with back-edge
- `caseLike` - three-way branch (simulates case/switch)
- `nestedIf` - nested conditionals with two merge points

## What I learned

Intersect captures 50-65% of the cost reduction over FlushAll with much simpler implementation. PhiInsert does better but adds complexity that might not be appropriate for a baseline JIT. My plan is to implement Intersect first, then explore PhiInsert as a follow-up.

## Installation

File in `MergeStateProto-Core.st` into a Pharo 13 image.

## Context

Part of my GSoC 2026 exploration for the Register Allocation project with Pharo Consortium. This prototype models the core algorithm I'd implement in `StackToRegisterMappingCogit`'s `mergeWithFixup:` method.

## Author

Apex Poudel - apexpoudel111@gmail.com
