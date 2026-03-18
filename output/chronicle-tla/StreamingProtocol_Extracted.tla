---- MODULE StreamingProtocol_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"H1", "H2", "H3"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"H1", "H2", "H3"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"H1", "H1">>,  \* crates/httpe/src/cq/types.rs:1785:10: 1785:15
  <<"H2", "H2">>,  \* crates/httpe/src/cq/types.rs:1785:10: 1785:15
  <<"H3", "H3">>  \* crates/httpe/src/cq/types.rs:1785:10: 1785:15
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cq::types::StreamingProtocol as std::clone::Clone>::clone at crates/httpe/src/cq/types.rs:1785:10: 1785:15
Transition_H1_To_H1 ==
  /\ state = "H1"
  /\ state' = "H1"

\* Extracted from:
\*   <cq::types::StreamingProtocol as std::clone::Clone>::clone at crates/httpe/src/cq/types.rs:1785:10: 1785:15
Transition_H2_To_H2 ==
  /\ state = "H2"
  /\ state' = "H2"

\* Extracted from:
\*   <cq::types::StreamingProtocol as std::clone::Clone>::clone at crates/httpe/src/cq/types.rs:1785:10: 1785:15
Transition_H3_To_H3 ==
  /\ state = "H3"
  /\ state' = "H3"

Next ==
  \/ Transition_H1_To_H1
  \/ Transition_H2_To_H2
  \/ Transition_H3_To_H3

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
NeverReaches_H1 == state /= "H1"
NeverReaches_H2 == state /= "H2"
NeverReaches_H3 == state /= "H3"

====
