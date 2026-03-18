---- MODULE PathPattern_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"CatchAll", "Exact", "Glob", "MidWildcard", "Prefix"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"CatchAll", "Exact", "Glob", "MidWildcard", "Prefix"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"CatchAll", "CatchAll">>,  \* crates/httpe/src/routing/routes.rs:19:17: 19:22
  <<"Exact", "Exact">>,  \* crates/httpe/src/routing/routes.rs:19:17: 19:22
  <<"Glob", "Glob">>,  \* crates/httpe/src/routing/routes.rs:19:17: 19:22
  <<"MidWildcard", "MidWildcard">>,  \* crates/httpe/src/routing/routes.rs:19:17: 19:22
  <<"Prefix", "Prefix">>  \* crates/httpe/src/routing/routes.rs:19:17: 19:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <routing::routes::PathPattern as std::clone::Clone>::clone at crates/httpe/src/routing/routes.rs:19:17: 19:22
Transition_CatchAll_To_CatchAll ==
  /\ state = "CatchAll"
  /\ state' = "CatchAll"

\* Extracted from:
\*   <routing::routes::PathPattern as std::clone::Clone>::clone at crates/httpe/src/routing/routes.rs:19:17: 19:22
Transition_Exact_To_Exact ==
  /\ state = "Exact"
  /\ state' = "Exact"

\* Extracted from:
\*   <routing::routes::PathPattern as std::clone::Clone>::clone at crates/httpe/src/routing/routes.rs:19:17: 19:22
Transition_Glob_To_Glob ==
  /\ state = "Glob"
  /\ state' = "Glob"

\* Extracted from:
\*   <routing::routes::PathPattern as std::clone::Clone>::clone at crates/httpe/src/routing/routes.rs:19:17: 19:22
Transition_MidWildcard_To_MidWildcard ==
  /\ state = "MidWildcard"
  /\ state' = "MidWildcard"

\* Extracted from:
\*   <routing::routes::PathPattern as std::clone::Clone>::clone at crates/httpe/src/routing/routes.rs:19:17: 19:22
Transition_Prefix_To_Prefix ==
  /\ state = "Prefix"
  /\ state' = "Prefix"

Next ==
  \/ Transition_CatchAll_To_CatchAll
  \/ Transition_Exact_To_Exact
  \/ Transition_Glob_To_Glob
  \/ Transition_MidWildcard_To_MidWildcard
  \/ Transition_Prefix_To_Prefix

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
NeverReaches_CatchAll == state /= "CatchAll"
NeverReaches_Exact == state /= "Exact"
NeverReaches_Glob == state /= "Glob"
NeverReaches_MidWildcard == state /= "MidWildcard"
NeverReaches_Prefix == state /= "Prefix"

====
