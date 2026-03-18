---- MODULE AdminListenerConfig_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Tcp", "Unix"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Tcp", "Unix"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Tcp", "Tcp">>,  \* crates/httpe/src/server/config.rs:266:17: 266:22
  <<"Unix", "Unix">>  \* crates/httpe/src/server/config.rs:266:17: 266:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <server::config::AdminListenerConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:266:17: 266:22
Transition_Tcp_To_Tcp ==
  /\ state = "Tcp"
  /\ state' = "Tcp"

\* Extracted from:
\*   <server::config::AdminListenerConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:266:17: 266:22
Transition_Unix_To_Unix ==
  /\ state = "Unix"
  /\ state' = "Unix"

Next ==
  \/ Transition_Tcp_To_Tcp
  \/ Transition_Unix_To_Unix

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
NeverReaches_Tcp == state /= "Tcp"
NeverReaches_Unix == state /= "Unix"

====
