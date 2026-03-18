---- MODULE HealthCheckMode_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Grpc", "Http"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Grpc", "Http"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Grpc", "Grpc">>,  \* crates/httpe/src/proxy/health.rs:48:17: 48:22
  <<"Http", "Http">>  \* crates/httpe/src/proxy/health.rs:48:17: 48:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <proxy::health::HealthCheckMode as std::clone::Clone>::clone at crates/httpe/src/proxy/health.rs:48:17: 48:22
Transition_Grpc_To_Grpc ==
  /\ state = "Grpc"
  /\ state' = "Grpc"

\* Extracted from:
\*   <proxy::health::HealthCheckMode as std::clone::Clone>::clone at crates/httpe/src/proxy/health.rs:48:17: 48:22
Transition_Http_To_Http ==
  /\ state = "Http"
  /\ state' = "Http"

Next ==
  \/ Transition_Grpc_To_Grpc
  \/ Transition_Http_To_Http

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
NeverReaches_Grpc == state /= "Grpc"
NeverReaches_Http == state /= "Http"

====
