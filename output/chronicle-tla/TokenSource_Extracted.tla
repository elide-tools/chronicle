---- MODULE TokenSource_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"BearerHeader", "Cookie", "Header", "QueryParam"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"BearerHeader", "Cookie", "Header", "QueryParam"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"BearerHeader", "BearerHeader">>,  \* crates/httpe/src/middleware/jwt_auth.rs:109:17: 109:22
  <<"Cookie", "Cookie">>,  \* crates/httpe/src/middleware/jwt_auth.rs:109:17: 109:22
  <<"Header", "Header">>,  \* crates/httpe/src/middleware/jwt_auth.rs:109:17: 109:22
  <<"QueryParam", "QueryParam">>  \* crates/httpe/src/middleware/jwt_auth.rs:109:17: 109:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <middleware::jwt_auth::TokenSource as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:109:17: 109:22
Transition_BearerHeader_To_BearerHeader ==
  /\ state = "BearerHeader"
  /\ state' = "BearerHeader"

\* Extracted from:
\*   <middleware::jwt_auth::TokenSource as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:109:17: 109:22
Transition_Cookie_To_Cookie ==
  /\ state = "Cookie"
  /\ state' = "Cookie"

\* Extracted from:
\*   <middleware::jwt_auth::TokenSource as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:109:17: 109:22
Transition_Header_To_Header ==
  /\ state = "Header"
  /\ state' = "Header"

\* Extracted from:
\*   <middleware::jwt_auth::TokenSource as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:109:17: 109:22
Transition_QueryParam_To_QueryParam ==
  /\ state = "QueryParam"
  /\ state' = "QueryParam"

Next ==
  \/ Transition_BearerHeader_To_BearerHeader
  \/ Transition_Cookie_To_Cookie
  \/ Transition_Header_To_Header
  \/ Transition_QueryParam_To_QueryParam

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
NeverReaches_BearerHeader == state /= "BearerHeader"
NeverReaches_Cookie == state /= "Cookie"
NeverReaches_Header == state /= "Header"
NeverReaches_QueryParam == state /= "QueryParam"

====
