---- MODULE DecoderInstruction_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"InsertCountIncrement", "SectionAck", "StreamCancel"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"InsertCountIncrement", "SectionAck", "StreamCancel"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"InsertCountIncrement", "InsertCountIncrement">>,  \* crates/httpe/src/protocol/h3/qpack.rs:670:17: 670:22
  <<"SectionAck", "SectionAck">>,  \* crates/httpe/src/protocol/h3/qpack.rs:670:17: 670:22
  <<"StreamCancel", "StreamCancel">>  \* crates/httpe/src/protocol/h3/qpack.rs:670:17: 670:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <protocol::h3::qpack::DecoderInstruction as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/qpack.rs:670:17: 670:22
Transition_InsertCountIncrement_To_InsertCountIncrement ==
  /\ state = "InsertCountIncrement"
  /\ state' = "InsertCountIncrement"

\* Extracted from:
\*   <protocol::h3::qpack::DecoderInstruction as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/qpack.rs:670:17: 670:22
Transition_SectionAck_To_SectionAck ==
  /\ state = "SectionAck"
  /\ state' = "SectionAck"

\* Extracted from:
\*   <protocol::h3::qpack::DecoderInstruction as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/qpack.rs:670:17: 670:22
Transition_StreamCancel_To_StreamCancel ==
  /\ state = "StreamCancel"
  /\ state' = "StreamCancel"

Next ==
  \/ Transition_InsertCountIncrement_To_InsertCountIncrement
  \/ Transition_SectionAck_To_SectionAck
  \/ Transition_StreamCancel_To_StreamCancel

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
NeverReaches_InsertCountIncrement == state /= "InsertCountIncrement"
NeverReaches_SectionAck == state /= "SectionAck"
NeverReaches_StreamCancel == state /= "StreamCancel"

====
