---- MODULE SseNetworkEventKind_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Failed", "LoadingFinished", "Request", "Response"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Failed", "LoadingFinished", "Request", "Response"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Failed", "Failed">>,  \* crates/httpe/src/cq/inspector.rs:209:21: 209:26
  <<"LoadingFinished", "LoadingFinished">>,  \* crates/httpe/src/cq/inspector.rs:209:21: 209:26
  <<"Request", "Request">>,  \* crates/httpe/src/cq/inspector.rs:209:21: 209:26
  <<"Response", "Response">>  \* crates/httpe/src/cq/inspector.rs:209:21: 209:26
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cq::inspector::SseNetworkEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/inspector.rs:209:21: 209:26
Transition_Failed_To_Failed ==
  /\ state = "Failed"
  /\ state' = "Failed"

\* Extracted from:
\*   <cq::inspector::SseNetworkEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/inspector.rs:209:21: 209:26
Transition_LoadingFinished_To_LoadingFinished ==
  /\ state = "LoadingFinished"
  /\ state' = "LoadingFinished"

\* Extracted from:
\*   <cq::inspector::SseNetworkEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/inspector.rs:209:21: 209:26
Transition_Request_To_Request ==
  /\ state = "Request"
  /\ state' = "Request"

\* Extracted from:
\*   <cq::inspector::SseNetworkEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/inspector.rs:209:21: 209:26
Transition_Response_To_Response ==
  /\ state = "Response"
  /\ state' = "Response"

Next ==
  \/ Transition_Failed_To_Failed
  \/ Transition_LoadingFinished_To_LoadingFinished
  \/ Transition_Request_To_Request
  \/ Transition_Response_To_Response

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
NeverReaches_Failed == state /= "Failed"
NeverReaches_LoadingFinished == state /= "LoadingFinished"
NeverReaches_Request == state /= "Request"
NeverReaches_Response == state /= "Response"

====
