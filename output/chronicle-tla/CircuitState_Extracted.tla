---- MODULE CircuitState_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Closed", "HalfOpen", "Open"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Closed"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Closed", "Open">>,  \* crates/httpe/src/session/circuit_breaker.rs:188:27: 188:45
  <<"HalfOpen", "Open">>,  \* crates/httpe/src/session/circuit_breaker.rs:194:25: 194:43
  <<"Open", "HalfOpen">>  \* crates/httpe/src/session/circuit_breaker.rs:147:29: 147:51
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   session::circuit_breaker::CircuitBreaker::record_failure at crates/httpe/src/session/circuit_breaker.rs:188:27: 188:45
Transition_Closed_To_Open ==
  /\ state = "Closed"
  /\ state' = "Open"

\* Extracted from:
\*   session::circuit_breaker::CircuitBreaker::record_failure at crates/httpe/src/session/circuit_breaker.rs:194:25: 194:43
Transition_HalfOpen_To_Open ==
  /\ state = "HalfOpen"
  /\ state' = "Open"

\* Extracted from:
\*   session::circuit_breaker::CircuitBreaker::allows at crates/httpe/src/session/circuit_breaker.rs:147:29: 147:51
Transition_Open_To_HalfOpen ==
  /\ state = "Open"
  /\ state' = "HalfOpen"

Next ==
  \/ Transition_Closed_To_Open
  \/ Transition_HalfOpen_To_Open
  \/ Transition_Open_To_HalfOpen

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
NeverReaches_HalfOpen == state /= "HalfOpen"
NeverReaches_Open == state /= "Open"

====
