---- MODULE IoSegment_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Bytes", "File"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Bytes", "File"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Bytes", "Bytes">>  \* crates/httpe/src/cq/protocol.rs:204:21: 204:55
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   cq::protocol::inject_header_into_h1_segments at crates/httpe/src/cq/protocol.rs:204:21: 204:55
Transition_Bytes_To_Bytes ==
  /\ state = "Bytes"
  /\ state' = "Bytes"

Next ==
  \/ Transition_Bytes_To_Bytes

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
NeverReaches_Bytes == state /= "Bytes"
NeverReaches_File == state /= "File"

====
