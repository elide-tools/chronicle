---- MODULE AccessLogCondition_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"PathPrefix", "PathRegex", "StatusRange"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"PathPrefix", "PathRegex", "StatusRange"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"PathPrefix", "PathPrefix">>,  \* crates/httpe/src/server/access_log.rs:506:17: 506:22
  <<"PathRegex", "PathRegex">>,  \* crates/httpe/src/server/access_log.rs:506:17: 506:22
  <<"StatusRange", "StatusRange">>  \* crates/httpe/src/server/access_log.rs:506:17: 506:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <server::access_log::AccessLogCondition as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:506:17: 506:22
Transition_PathPrefix_To_PathPrefix ==
  /\ state = "PathPrefix"
  /\ state' = "PathPrefix"

\* Extracted from:
\*   <server::access_log::AccessLogCondition as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:506:17: 506:22
Transition_PathRegex_To_PathRegex ==
  /\ state = "PathRegex"
  /\ state' = "PathRegex"

\* Extracted from:
\*   <server::access_log::AccessLogCondition as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:506:17: 506:22
Transition_StatusRange_To_StatusRange ==
  /\ state = "StatusRange"
  /\ state' = "StatusRange"

Next ==
  \/ Transition_PathPrefix_To_PathPrefix
  \/ Transition_PathRegex_To_PathRegex
  \/ Transition_StatusRange_To_StatusRange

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
NeverReaches_PathPrefix == state /= "PathPrefix"
NeverReaches_PathRegex == state /= "PathRegex"
NeverReaches_StatusRange == state /= "StatusRange"

====
