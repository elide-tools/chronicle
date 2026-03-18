---- MODULE LoadBalanceStrategy_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"ConsistentHash", "Cookie", "First", "LeastConnections", "Random", "RoundRobin"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"ConsistentHash", "Cookie", "First", "LeastConnections", "Random", "RoundRobin"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"ConsistentHash", "ConsistentHash">>,  \* crates/httpe/src/proxy/reverse.rs:199:17: 199:22
  <<"Cookie", "Cookie">>,  \* crates/httpe/src/proxy/reverse.rs:199:17: 199:22
  <<"First", "First">>,  \* crates/httpe/src/proxy/reverse.rs:199:17: 199:22
  <<"LeastConnections", "LeastConnections">>,  \* crates/httpe/src/proxy/reverse.rs:199:17: 199:22
  <<"Random", "Random">>,  \* crates/httpe/src/proxy/reverse.rs:199:17: 199:22
  <<"RoundRobin", "RoundRobin">>  \* crates/httpe/src/proxy/reverse.rs:199:17: 199:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <proxy::reverse::LoadBalanceStrategy as std::clone::Clone>::clone at crates/httpe/src/proxy/reverse.rs:199:17: 199:22
Transition_ConsistentHash_To_ConsistentHash ==
  /\ state = "ConsistentHash"
  /\ state' = "ConsistentHash"

\* Extracted from:
\*   <proxy::reverse::LoadBalanceStrategy as std::clone::Clone>::clone at crates/httpe/src/proxy/reverse.rs:199:17: 199:22
Transition_Cookie_To_Cookie ==
  /\ state = "Cookie"
  /\ state' = "Cookie"

\* Extracted from:
\*   <proxy::reverse::LoadBalanceStrategy as std::clone::Clone>::clone at crates/httpe/src/proxy/reverse.rs:199:17: 199:22
Transition_First_To_First ==
  /\ state = "First"
  /\ state' = "First"

\* Extracted from:
\*   <proxy::reverse::LoadBalanceStrategy as std::clone::Clone>::clone at crates/httpe/src/proxy/reverse.rs:199:17: 199:22
Transition_LeastConnections_To_LeastConnections ==
  /\ state = "LeastConnections"
  /\ state' = "LeastConnections"

\* Extracted from:
\*   <proxy::reverse::LoadBalanceStrategy as std::clone::Clone>::clone at crates/httpe/src/proxy/reverse.rs:199:17: 199:22
Transition_Random_To_Random ==
  /\ state = "Random"
  /\ state' = "Random"

\* Extracted from:
\*   <proxy::reverse::LoadBalanceStrategy as std::clone::Clone>::clone at crates/httpe/src/proxy/reverse.rs:199:17: 199:22
Transition_RoundRobin_To_RoundRobin ==
  /\ state = "RoundRobin"
  /\ state' = "RoundRobin"

Next ==
  \/ Transition_ConsistentHash_To_ConsistentHash
  \/ Transition_Cookie_To_Cookie
  \/ Transition_First_To_First
  \/ Transition_LeastConnections_To_LeastConnections
  \/ Transition_Random_To_Random
  \/ Transition_RoundRobin_To_RoundRobin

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
NeverReaches_ConsistentHash == state /= "ConsistentHash"
NeverReaches_Cookie == state /= "Cookie"
NeverReaches_First == state /= "First"
NeverReaches_LeastConnections == state /= "LeastConnections"
NeverReaches_Random == state /= "Random"
NeverReaches_RoundRobin == state /= "RoundRobin"

====
