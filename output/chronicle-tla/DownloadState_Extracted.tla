---- MODULE DownloadState_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Active", "Cancelled", "Completed", "Failed", "Paused", "Pending"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Active", "Cancelled", "Completed", "Failed", "Pending"}

\* Terminal states (appear as targets but never as transition sources)
TerminalStates == {"Paused"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Active", "Paused">>,  \* crates/httpe/src/session/session.rs:216:22: 216:43
  <<"Pending", "Paused">>  \* crates/httpe/src/session/session.rs:228:22: 228:43
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   session::session::Session::pause at crates/httpe/src/session/session.rs:216:22: 216:43
Transition_Active_To_Paused ==
  /\ state = "Active"
  /\ state' = "Paused"

\* Extracted from:
\*   session::session::Session::pause at crates/httpe/src/session/session.rs:228:22: 228:43
Transition_Pending_To_Paused ==
  /\ state = "Pending"
  /\ state' = "Paused"

Next ==
  \/ Transition_Active_To_Paused
  \/ Transition_Pending_To_Paused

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
NeverReaches_Active == state /= "Active"
NeverReaches_Cancelled == state /= "Cancelled"
NeverReaches_Completed == state /= "Completed"
NeverReaches_Failed == state /= "Failed"
NeverReaches_Paused == state /= "Paused"
NeverReaches_Pending == state /= "Pending"

====
