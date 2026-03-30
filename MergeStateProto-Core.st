"
MergeStateProto-Core
======================
Prototype for multi-state abstract interpretation at control flow
merge points, modeling the core algorithm for the Pharo VM GSoC
register allocation project.

Author: Apex Poudel
Date: March 2026
"

"============ Abstract State (per-branch register model) ============"

Object subclass: #MsAbstractState
	instanceVariableNames: 'registerMap stackDepth id'
	classVariableNames: ''
	package: 'MergeStateProto-Core'.

MsAbstractState class >> withRegisters: n id: anId
	^ self new initRegisters: n id: anId

MsAbstractState >> initRegisters: n id: anId
	registerMap := Dictionary new.
	1 to: n do: [ :i |
		registerMap at: ('R', (i - 1) printString) put: #empty ].
	stackDepth := 0.
	id := anId.

MsAbstractState >> id
	^ id

MsAbstractState >> id: anId
	id := anId

MsAbstractState >> registerMap
	^ registerMap

MsAbstractState >> registerMap: aDict
	registerMap := aDict

MsAbstractState >> stackDepth
	^ stackDepth

MsAbstractState >> stackDepth: n
	stackDepth := n

MsAbstractState >> registerCount
	^ registerMap size

MsAbstractState >> usedRegisters
	^ registerMap associations select: [ :a | a value ~= #empty ]

MsAbstractState >> usedRegisterCount
	^ self usedRegisters size

MsAbstractState >> utilization
	registerMap ifEmpty: [ ^ 0.0 ].
	^ self usedRegisterCount / registerMap size asFloat * 100.0

MsAbstractState >> assignRegister: regName value: aValue
	registerMap at: regName put: aValue

MsAbstractState >> freeRegister: regName
	registerMap at: regName put: #empty

MsAbstractState >> valueIn: regName
	^ registerMap at: regName ifAbsent: [ #empty ]

MsAbstractState >> findFreeRegister
	registerMap keysAndValuesDo: [ :k :v |
		v = #empty ifTrue: [ ^ k ] ].
	^ nil

MsAbstractState >> deepCopy
	| copy |
	copy := self class new.
	copy registerMap: registerMap copy.
	copy stackDepth: stackDepth.
	copy id: id.
	^ copy

MsAbstractState >> printOn: aStream
	aStream nextPutAll: 'State(', id printString, ')['.
	registerMap keys sorted
		do: [ :k | aStream nextPutAll: k, '=', (registerMap at: k) printString ]
		separatedBy: [ aStream nextPutAll: ', ' ].
	aStream nextPut: $].


"============ Bytecode Pattern Generator ============"

Object subclass: #MsBytecodePattern
	instanceVariableNames: ''
	classVariableNames: ''
	package: 'MergeStateProto-Core'.

MsBytecodePattern class >> ifTrueIfFalse
	"Pattern: push push compare | branch | true: push push mul | false: push add | merge | return"
	^ OrderedCollection new
		add: #(push 'receiver');
		add: #(push 'arg1');
		add: #(send '>');        "consumes 2, produces 1"
		add: #(branchIfFalse 'elseBlock');
		"-- true path --"
		add: #(push 'lit1');
		add: #(push 'lit2');
		add: #(send '*');        "consumes 2, produces 1"
		add: #(jump 'mergePoint');
		"-- false path --"
		add: #(label 'elseBlock');
		add: #(push 'lit3');
		add: #(send '+');
		"-- merge --"
		add: #(label 'mergePoint');
		add: #(return);
		yourself

MsBytecodePattern class >> whileTrue
	"Pattern: loop header | condition | branch exit | body with pushes | jump back | merge"
	^ OrderedCollection new
		add: #(label 'loopHeader');
		add: #(push 'counter');
		add: #(push 'limit');
		add: #(send '<');
		add: #(branchIfFalse 'loopExit');
		"-- loop body --"
		add: #(push 'element');
		add: #(send 'process');
		add: #(pop);
		add: #(push 'counter');
		add: #(push 'one');
		add: #(send '+');
		add: #(store 'counter');
		add: #(jump 'loopHeader');
		"-- exit --"
		add: #(label 'loopExit');
		add: #(return);
		yourself

MsBytecodePattern class >> caseLike
	"Three-way branch simulating a case/switch"
	^ OrderedCollection new
		add: #(push 'selector');
		add: #(push 'case1');
		add: #(send '=');
		add: #(branchIfTrue 'handleCase1');
		add: #(push 'selector');
		add: #(push 'case2');
		add: #(send '=');
		add: #(branchIfTrue 'handleCase2');
		"-- default case --"
		add: #(push 'defaultVal');
		add: #(jump 'mergePoint');
		"-- case 1 --"
		add: #(label 'handleCase1');
		add: #(push 'val1');
		add: #(push 'extra1');
		add: #(send '+');
		add: #(jump 'mergePoint');
		"-- case 2 --"
		add: #(label 'handleCase2');
		add: #(push 'val2');
		add: #(jump 'mergePoint');
		"-- merge --"
		add: #(label 'mergePoint');
		add: #(return);
		yourself

MsBytecodePattern class >> nestedIf
	"Nested conditionals with two merge points"
	^ OrderedCollection new
		add: #(push 'x');
		add: #(push 'zero');
		add: #(send '>');
		add: #(branchIfFalse 'outerElse');
		"-- outer true --"
		add: #(push 'x');
		add: #(push 'ten');
		add: #(send '<');
		add: #(branchIfFalse 'innerElse');
		"-- inner true --"
		add: #(push 'smallPositive');
		add: #(jump 'innerMerge');
		"-- inner false --"
		add: #(label 'innerElse');
		add: #(push 'largePositive');
		add: #(label 'innerMerge');
		add: #(jump 'outerMerge');
		"-- outer false --"
		add: #(label 'outerElse');
		add: #(push 'negative');
		add: #(label 'outerMerge');
		add: #(return);
		yourself


"============ Merge Strategies ============"

Object subclass: #MsMergeStrategy
	instanceVariableNames: ''
	classVariableNames: ''
	package: 'MergeStateProto-Core'.

MsMergeStrategy >> merge: stateCollection
	"Merge multiple abstract states into one. Subclass responsibility."
	self subclassResponsibility

MsMergeStrategy >> name
	self subclassResponsibility


"--- FlushAll (current Cogit behavior) ---"

MsMergeStrategy subclass: #MsFlushAllStrategy
	instanceVariableNames: ''
	classVariableNames: ''
	package: 'MergeStateProto-Core'.

MsFlushAllStrategy >> name
	^ 'FlushAll'

MsFlushAllStrategy >> merge: stateCollection
	"Discard all register assignments. Everything goes to stack."
	| result n |
	n := stateCollection first registerCount.
	result := MsAbstractState withRegisters: n id: #merged.
	"All registers are empty — the flush-all approach"
	^ result


"--- Intersect (keep agreements only) ---"

MsMergeStrategy subclass: #MsIntersectStrategy
	instanceVariableNames: ''
	classVariableNames: ''
	package: 'MergeStateProto-Core'.

MsIntersectStrategy >> name
	^ 'Intersect'

MsIntersectStrategy >> merge: stateCollection
	"Keep a register assignment only if ALL incoming states agree on its value."
	| result n regNames |
	n := stateCollection first registerCount.
	result := MsAbstractState withRegisters: n id: #merged.
	regNames := stateCollection first registerMap keys.
	
	regNames do: [ :reg |
		| values allSame |
		values := stateCollection collect: [ :s | s valueIn: reg ].
		allSame := values asSet size = 1.
		(allSame and: [ values first ~= #empty ])
			ifTrue: [ result assignRegister: reg value: values first ]
			ifFalse: [ result freeRegister: reg ] ].
	
	^ result


"--- PhiInsert (insert phi nodes at conflicts) ---"

MsMergeStrategy subclass: #MsPhiInsertStrategy
	instanceVariableNames: ''
	classVariableNames: ''
	package: 'MergeStateProto-Core'.

MsPhiInsertStrategy >> name
	^ 'PhiInsert'

MsPhiInsertStrategy >> merge: stateCollection
	"At each register:
	  - If all states agree: keep the value
	  - If states disagree but all have a value: insert phi (keep register, mark as phi)
	  - If some states have empty: spill to stack"
	| result n regNames |
	n := stateCollection first registerCount.
	result := MsAbstractState withRegisters: n id: #merged.
	regNames := stateCollection first registerMap keys.
	
	regNames do: [ :reg |
		| values allHaveValue allSame |
		values := stateCollection collect: [ :s | s valueIn: reg ].
		allHaveValue := values allSatisfy: [ :v | v ~= #empty ].
		allSame := values asSet size = 1.
		
		allSame
			ifTrue: [
				values first = #empty
					ifFalse: [ result assignRegister: reg value: values first ] ]
			ifFalse: [
				allHaveValue
					ifTrue: [
						"All branches use this register but with different values.
						 Insert a phi — the register stays allocated."
						result assignRegister: reg value: ('phi(', (', ' join: values), ')') ]
					ifFalse: [
						"Some branches don't use this register — must spill"
						result freeRegister: reg ] ] ].
	
	^ result


"============ Cost Model ============"

Object subclass: #MsCostModel
	instanceVariableNames: ''
	classVariableNames: ''
	package: 'MergeStateProto-Core'.

MsCostModel class >> spillCost
	"Cost of moving a value from register to stack (memory store)"
	^ 4

MsCostModel class >> phiResolutionCost
	"Cost of a phi resolution (conditional move or extra branch)"
	^ 2

MsCostModel class >> registerMoveCost
	"Cost of register-to-register move"
	^ 1

MsCostModel class >> computeCost: originalStates mergedState: mergedState strategy: strategyName
	"Compute the total cost of a merge strategy.
	 Cost = spills * spillCost + phis * phiCost"
	| totalCost spillCount phiCount maxUsed |
	spillCount := 0.
	phiCount := 0.
	
	maxUsed := (originalStates collect: [ :s | s usedRegisterCount ]) max.
	
	mergedState registerMap keysAndValuesDo: [ :reg :val |
		val = #empty ifTrue: [
			"Register was freed — might need a spill if any incoming state had a value"
			(originalStates anySatisfy: [ :s | (s valueIn: reg) ~= #empty ]) ifTrue: [
				spillCount := spillCount + 1 ] ].
		(val isString and: [ val beginsWith: 'phi(' ]) ifTrue: [
			phiCount := phiCount + 1 ] ].
	
	totalCost := (spillCount * self spillCost) + (phiCount * self phiResolutionCost).
	^ Dictionary new
		at: #strategy put: strategyName;
		at: #spills put: spillCount;
		at: #phis put: phiCount;
		at: #totalCost put: totalCost;
		at: #utilization put: mergedState utilization;
		yourself


"============ Abstract Interpreter (multi-state) ============"

Object subclass: #MsAbstractInterpreter
	instanceVariableNames: 'numRegisters pattern strategies'
	classVariableNames: ''
	package: 'MergeStateProto-Core'.

MsAbstractInterpreter >> registers: n
	numRegisters := n

MsAbstractInterpreter >> pattern: aBytecodePattern
	pattern := aBytecodePattern

MsAbstractInterpreter >> runAllStrategies
	"Run the pattern through each merge strategy and compare costs"
	| results |
	strategies := {
		MsFlushAllStrategy new.
		MsIntersectStrategy new.
		MsPhiInsertStrategy new }.
	
	results := OrderedCollection new.
	
	strategies do: [ :strategy |
		| statesAtMerge mergedState cost |
		statesAtMerge := self simulateToMerge.
		mergedState := strategy merge: statesAtMerge.
		cost := MsCostModel 
			computeCost: statesAtMerge 
			mergedState: mergedState 
			strategy: strategy name.
		results add: cost ].
	
	^ results

MsAbstractInterpreter >> simulateToMerge
	"Walk the pattern, forking state at branches, and return
	 the collection of states that arrive at the first merge point.
	 Simplified: we just simulate two diverging paths."
	| baseState stateA stateB valCounter |
	baseState := MsAbstractState withRegisters: numRegisters id: #base.
	valCounter := 0.
	
	"Walk common prefix until branch"
	pattern do: [ :instr |
		| op |
		op := instr first.
		op = #push ifTrue: [
			| reg |
			valCounter := valCounter + 1.
			reg := baseState findFreeRegister.
			reg ifNotNil: [
				baseState assignRegister: reg value: ('v', valCounter printString) ].
			baseState stackDepth: baseState stackDepth + 1 ].
		op = #send ifTrue: [
			"Consumes top 2 stack values, produces 1 — simplified"
			baseState stackDepth: (baseState stackDepth - 1 max: 0) ].
		op = #branchIfFalse ifTrue: [ "We've hit the branch — fork here" 
			^ self forkAndSimulate: baseState pattern: pattern valCounter: valCounter ].
		op = #branchIfTrue ifTrue: [
			^ self forkAndSimulate: baseState pattern: pattern valCounter: valCounter ] ].
	
	"No branch found — return single state"
	^ { baseState }

MsAbstractInterpreter >> forkAndSimulate: baseState pattern: aPattern valCounter: startCounter
	"Fork the base state into two branches, simulate each, return both."
	| stateA stateB counterA counterB inTrue labelMap |
	stateA := baseState deepCopy.
	stateA id: #trueBranch.
	stateB := baseState deepCopy.
	stateB id: #falseBranch.
	counterA := startCounter.
	counterB := startCounter.
	
	"Find where the else label and merge label are"
	labelMap := Dictionary new.
	aPattern doWithIndex: [ :instr :idx |
		instr first = #label ifTrue: [
			labelMap at: instr second put: idx ] ].
	
	"Simulate true branch: instructions after branch until jump"
	inTrue := false.
	aPattern do: [ :instr |
		| op |
		op := instr first.
		op = #branchIfFalse ifTrue: [ inTrue := true ]. "start of true path"
		op = #branchIfTrue ifTrue: [ inTrue := true ].
		(inTrue and: [ op = #push ]) ifTrue: [
			| reg |
			counterA := counterA + 1.
			reg := stateA findFreeRegister.
			reg ifNotNil: [
				stateA assignRegister: reg value: ('v', counterA printString) ] ].
		(inTrue and: [ op = #send ]) ifTrue: [
			"Simplified send: might change register state"
			stateA stackDepth: (stateA stackDepth - 1 max: 0) ].
		(inTrue and: [ op = #jump ]) ifTrue: [ inTrue := false ] ].
	
	"Simulate false branch: instructions after else label until merge label"
	| inFalse |
	inFalse := false.
	aPattern do: [ :instr |
		| op |
		op := instr first.
		(op = #label and: [ instr second endsWith: 'Block' ]) ifTrue: [ inFalse := true ].
		(op = #label and: [ instr second endsWith: 'Point' ]) ifTrue: [ inFalse := false ].
		(inFalse and: [ op = #push ]) ifTrue: [
			| reg |
			counterB := counterB + 1.
			reg := stateB findFreeRegister.
			reg ifNotNil: [
				stateB assignRegister: reg value: ('v', counterB printString) ] ].
		(inFalse and: [ op = #send ]) ifTrue: [
			stateB stackDepth: (stateB stackDepth - 1 max: 0) ] ].
	
	^ { stateA. stateB }

MsAbstractInterpreter >> reportAllStrategies
	"Print a comparison table"
	| results |
	results := self runAllStrategies.
	
	Transcript cr.
	Transcript show: '=== Merge Strategy Comparison (', numRegisters printString, ' registers) ==='; cr.
	Transcript show: 'Strategy       | Cost | Spills | Phis | Utilization'; cr.
	Transcript show: '---------------+------+--------+------+------------'; cr.
	
	results do: [ :r |
		Transcript
			show: (r at: #strategy) padded: #right to: 15 with: $ ;
			show: '| ';
			show: ((r at: #totalCost) printString padded: #right to: 5 with: $ );
			show: '| ';
			show: ((r at: #spills) printString padded: #right to: 7 with: $ );
			show: '| ';
			show: ((r at: #phis) printString padded: #right to: 5 with: $ );
			show: '| ';
			show: ((r at: #utilization) printShowingDecPlaces: 1);
			show: '%';
			cr ].
	
	^ results
