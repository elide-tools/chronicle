---- MODULE RouteMatchResult_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Matched", "MethodNotAllowed", "NotFound"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Matched", "MethodNotAllowed", "NotFound"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Matched", "Matched">>,  \* crates/httpe/src/cq/dispatch.rs:1246:17: 1246:22
  <<"MethodNotAllowed", "MethodNotAllowed">>,  \* crates/httpe/src/cq/dispatch.rs:1246:17: 1246:22
  <<"NotFound", "NotFound">>  \* crates/httpe/src/cq/dispatch.rs:1246:17: 1246:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cq::dispatch::RouteMatchResult as std::clone::Clone>::clone at crates/httpe/src/cq/dispatch.rs:1246:17: 1246:22
Transition_Matched_To_Matched ==
  /\ state = "Matched"
  /\ state' = "Matched"

\* Extracted from:
\*   <cq::dispatch::RouteMatchResult as std::clone::Clone>::clone at crates/httpe/src/cq/dispatch.rs:1246:17: 1246:22
Transition_MethodNotAllowed_To_MethodNotAllowed ==
  /\ state = "MethodNotAllowed"
  /\ state' = "MethodNotAllowed"

\* Extracted from:
\*   <cq::dispatch::RouteMatchResult as std::clone::Clone>::clone at crates/httpe/src/cq/dispatch.rs:1246:17: 1246:22
Transition_NotFound_To_NotFound ==
  /\ state = "NotFound"
  /\ state' = "NotFound"

Next ==
  \/ Transition_Matched_To_Matched
  \/ Transition_MethodNotAllowed_To_MethodNotAllowed
  \/ Transition_NotFound_To_NotFound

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
NeverReaches_Matched == state /= "Matched"
NeverReaches_MethodNotAllowed == state /= "MethodNotAllowed"
NeverReaches_NotFound == state /= "NotFound"

====
