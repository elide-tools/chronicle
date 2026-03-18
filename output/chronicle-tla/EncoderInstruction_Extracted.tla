---- MODULE EncoderInstruction_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Duplicate", "InsertLiteral", "InsertNameRef", "SetCapacity"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Duplicate", "InsertLiteral", "InsertNameRef", "SetCapacity"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Duplicate", "Duplicate">>,  \* crates/httpe/src/protocol/h3/qpack.rs:653:17: 653:22
  <<"InsertLiteral", "InsertLiteral">>,  \* crates/httpe/src/protocol/h3/qpack.rs:653:17: 653:22
  <<"InsertNameRef", "InsertNameRef">>,  \* crates/httpe/src/protocol/h3/qpack.rs:653:17: 653:22
  <<"SetCapacity", "SetCapacity">>  \* crates/httpe/src/protocol/h3/qpack.rs:653:17: 653:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <protocol::h3::qpack::EncoderInstruction as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/qpack.rs:653:17: 653:22
Transition_Duplicate_To_Duplicate ==
  /\ state = "Duplicate"
  /\ state' = "Duplicate"

\* Extracted from:
\*   <protocol::h3::qpack::EncoderInstruction as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/qpack.rs:653:17: 653:22
Transition_InsertLiteral_To_InsertLiteral ==
  /\ state = "InsertLiteral"
  /\ state' = "InsertLiteral"

\* Extracted from:
\*   <protocol::h3::qpack::EncoderInstruction as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/qpack.rs:653:17: 653:22
Transition_InsertNameRef_To_InsertNameRef ==
  /\ state = "InsertNameRef"
  /\ state' = "InsertNameRef"

\* Extracted from:
\*   <protocol::h3::qpack::EncoderInstruction as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/qpack.rs:653:17: 653:22
Transition_SetCapacity_To_SetCapacity ==
  /\ state = "SetCapacity"
  /\ state' = "SetCapacity"

Next ==
  \/ Transition_Duplicate_To_Duplicate
  \/ Transition_InsertLiteral_To_InsertLiteral
  \/ Transition_InsertNameRef_To_InsertNameRef
  \/ Transition_SetCapacity_To_SetCapacity

Spec == Init /\ [][Next]_state /\ WF_state(Next)

\* Safety: every transition must be in the extracted transition set.
TransitionSafe ==
  \E from \in States, to \in States :
    /\ state = from
    /\ state' = to
    /\ <<from, to>> \in AllowedTransitions

TransitionSafety == [][TransitionSafe \/ UNCHANGED state]_state

\* Reachability: these properties should be VIOLATED by TLC,
\* proving that the state is reachable. If TLC says "satisfied",
\* the state is unreachable from the initial states.
NeverReaches_Duplicate == state /= "Duplicate"
NeverReaches_InsertLiteral == state /= "InsertLiteral"
NeverReaches_InsertNameRef == state /= "InsertNameRef"
NeverReaches_SetCapacity == state /= "SetCapacity"

====
