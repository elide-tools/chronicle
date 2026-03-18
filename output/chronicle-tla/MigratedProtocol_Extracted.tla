---- MODULE MigratedProtocol_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"H1Idle", "H2", "L4Relay"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"H1Idle", "H2", "L4Relay"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"H1Idle", "H1Idle">>,  \* crates/httpe/src/cq/migrate.rs:930:41: 930:46
  <<"H2", "H2">>,  \* crates/httpe/src/cq/migrate.rs:930:41: 930:46
  <<"L4Relay", "L4Relay">>  \* crates/httpe/src/cq/migrate.rs:930:41: 930:46
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cq::migrate::MigratedProtocol as std::clone::Clone>::clone at crates/httpe/src/cq/migrate.rs:930:41: 930:46
Transition_H1Idle_To_H1Idle ==
  /\ state = "H1Idle"
  /\ state' = "H1Idle"

\* Extracted from:
\*   <cq::migrate::MigratedProtocol as std::clone::Clone>::clone at crates/httpe/src/cq/migrate.rs:930:41: 930:46
Transition_H2_To_H2 ==
  /\ state = "H2"
  /\ state' = "H2"

\* Extracted from:
\*   <cq::migrate::MigratedProtocol as std::clone::Clone>::clone at crates/httpe/src/cq/migrate.rs:930:41: 930:46
Transition_L4Relay_To_L4Relay ==
  /\ state = "L4Relay"
  /\ state' = "L4Relay"

Next ==
  \/ Transition_H1Idle_To_H1Idle
  \/ Transition_H2_To_H2
  \/ Transition_L4Relay_To_L4Relay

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
NeverReaches_H1Idle == state /= "H1Idle"
NeverReaches_H2 == state /= "H2"
NeverReaches_L4Relay == state /= "L4Relay"

====
