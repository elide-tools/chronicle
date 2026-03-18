---- MODULE RateLimitKey_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Cookie", "Header", "Ip", "Query"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Cookie", "Header", "Ip", "Query"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Cookie", "Cookie">>,  \* crates/httpe/src/middleware/rate_limit.rs:39:17: 39:22
  <<"Header", "Header">>,  \* crates/httpe/src/middleware/rate_limit.rs:39:17: 39:22
  <<"Ip", "Ip">>,  \* crates/httpe/src/middleware/rate_limit.rs:39:17: 39:22
  <<"Query", "Query">>  \* crates/httpe/src/middleware/rate_limit.rs:39:17: 39:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <middleware::rate_limit::RateLimitKey as std::clone::Clone>::clone at crates/httpe/src/middleware/rate_limit.rs:39:17: 39:22
Transition_Cookie_To_Cookie ==
  /\ state = "Cookie"
  /\ state' = "Cookie"

\* Extracted from:
\*   <middleware::rate_limit::RateLimitKey as std::clone::Clone>::clone at crates/httpe/src/middleware/rate_limit.rs:39:17: 39:22
Transition_Header_To_Header ==
  /\ state = "Header"
  /\ state' = "Header"

\* Extracted from:
\*   <middleware::rate_limit::RateLimitKey as std::clone::Clone>::clone at crates/httpe/src/middleware/rate_limit.rs:39:17: 39:22
Transition_Ip_To_Ip ==
  /\ state = "Ip"
  /\ state' = "Ip"

\* Extracted from:
\*   <middleware::rate_limit::RateLimitKey as std::clone::Clone>::clone at crates/httpe/src/middleware/rate_limit.rs:39:17: 39:22
Transition_Query_To_Query ==
  /\ state = "Query"
  /\ state' = "Query"

Next ==
  \/ Transition_Cookie_To_Cookie
  \/ Transition_Header_To_Header
  \/ Transition_Ip_To_Ip
  \/ Transition_Query_To_Query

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
NeverReaches_Cookie == state /= "Cookie"
NeverReaches_Header == state /= "Header"
NeverReaches_Ip == state /= "Ip"
NeverReaches_Query == state /= "Query"

====
