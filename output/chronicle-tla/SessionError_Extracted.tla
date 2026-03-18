---- MODULE SessionError_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"CircuitOpen", "InvalidState", "TaskNotFound", "Transport"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"InvalidState", "TaskNotFound"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"CircuitOpen", "CircuitOpen">>,  \* crates/httpe/src/session/session.rs:44:17: 44:22
  <<"InvalidState", "InvalidState">>,  \* crates/httpe/src/session/session.rs:44:17: 44:22
  <<"TaskNotFound", "TaskNotFound">>,  \* crates/httpe/src/session/session.rs:44:17: 44:22
  <<"Transport", "Transport">>  \* crates/httpe/src/session/session.rs:44:17: 44:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <session::session::SessionError as std::clone::Clone>::clone at crates/httpe/src/session/session.rs:44:17: 44:22
Transition_CircuitOpen_To_CircuitOpen ==
  /\ state = "CircuitOpen"
  /\ state' = "CircuitOpen"

\* Extracted from:
\*   <session::session::SessionError as std::clone::Clone>::clone at crates/httpe/src/session/session.rs:44:17: 44:22
Transition_InvalidState_To_InvalidState ==
  /\ state = "InvalidState"
  /\ state' = "InvalidState"

\* Extracted from:
\*   <session::session::SessionError as std::clone::Clone>::clone at crates/httpe/src/session/session.rs:44:17: 44:22
Transition_TaskNotFound_To_TaskNotFound ==
  /\ state = "TaskNotFound"
  /\ state' = "TaskNotFound"

\* Extracted from:
\*   <session::session::SessionError as std::clone::Clone>::clone at crates/httpe/src/session/session.rs:44:17: 44:22
Transition_Transport_To_Transport ==
  /\ state = "Transport"
  /\ state' = "Transport"

Next ==
  \/ Transition_CircuitOpen_To_CircuitOpen
  \/ Transition_InvalidState_To_InvalidState
  \/ Transition_TaskNotFound_To_TaskNotFound
  \/ Transition_Transport_To_Transport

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
NeverReaches_CircuitOpen == state /= "CircuitOpen"
NeverReaches_InvalidState == state /= "InvalidState"
NeverReaches_TaskNotFound == state /= "TaskNotFound"
NeverReaches_Transport == state /= "Transport"

====
