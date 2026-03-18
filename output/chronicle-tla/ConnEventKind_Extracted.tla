---- MODULE ConnEventKind_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Closed", "Opened"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Closed", "Opened"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Closed", "Closed">>,  \* crates/httpe/src/cq/packet_tap.rs:101:17: 101:22
  <<"Opened", "Opened">>  \* crates/httpe/src/cq/packet_tap.rs:101:17: 101:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cq::packet_tap::ConnEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:101:17: 101:22
Transition_Closed_To_Closed ==
  /\ state = "Closed"
  /\ state' = "Closed"

\* Extracted from:
\*   <cq::packet_tap::ConnEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:101:17: 101:22
Transition_Opened_To_Opened ==
  /\ state = "Opened"
  /\ state' = "Opened"

Next ==
  \/ Transition_Closed_To_Closed
  \/ Transition_Opened_To_Opened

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
NeverReaches_Closed == state /= "Closed"
NeverReaches_Opened == state /= "Opened"

====
