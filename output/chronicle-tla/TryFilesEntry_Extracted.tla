---- MODULE TryFilesEntry_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Literal", "StatusCode", "Uri", "UriAppend", "UriTrailingSlash"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Literal", "StatusCode", "Uri", "UriAppend", "UriTrailingSlash"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Literal", "Literal">>,  \* crates/httpe/src/routing/static_files.rs:903:17: 903:22
  <<"StatusCode", "StatusCode">>,  \* crates/httpe/src/routing/static_files.rs:903:17: 903:22
  <<"Uri", "Uri">>,  \* crates/httpe/src/routing/static_files.rs:903:17: 903:22
  <<"UriAppend", "UriAppend">>,  \* crates/httpe/src/routing/static_files.rs:903:17: 903:22
  <<"UriTrailingSlash", "UriTrailingSlash">>  \* crates/httpe/src/routing/static_files.rs:903:17: 903:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <routing::static_files::TryFilesEntry as std::clone::Clone>::clone at crates/httpe/src/routing/static_files.rs:903:17: 903:22
Transition_Literal_To_Literal ==
  /\ state = "Literal"
  /\ state' = "Literal"

\* Extracted from:
\*   <routing::static_files::TryFilesEntry as std::clone::Clone>::clone at crates/httpe/src/routing/static_files.rs:903:17: 903:22
Transition_StatusCode_To_StatusCode ==
  /\ state = "StatusCode"
  /\ state' = "StatusCode"

\* Extracted from:
\*   <routing::static_files::TryFilesEntry as std::clone::Clone>::clone at crates/httpe/src/routing/static_files.rs:903:17: 903:22
Transition_Uri_To_Uri ==
  /\ state = "Uri"
  /\ state' = "Uri"

\* Extracted from:
\*   <routing::static_files::TryFilesEntry as std::clone::Clone>::clone at crates/httpe/src/routing/static_files.rs:903:17: 903:22
Transition_UriAppend_To_UriAppend ==
  /\ state = "UriAppend"
  /\ state' = "UriAppend"

\* Extracted from:
\*   <routing::static_files::TryFilesEntry as std::clone::Clone>::clone at crates/httpe/src/routing/static_files.rs:903:17: 903:22
Transition_UriTrailingSlash_To_UriTrailingSlash ==
  /\ state = "UriTrailingSlash"
  /\ state' = "UriTrailingSlash"

Next ==
  \/ Transition_Literal_To_Literal
  \/ Transition_StatusCode_To_StatusCode
  \/ Transition_Uri_To_Uri
  \/ Transition_UriAppend_To_UriAppend
  \/ Transition_UriTrailingSlash_To_UriTrailingSlash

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
NeverReaches_Literal == state /= "Literal"
NeverReaches_StatusCode == state /= "StatusCode"
NeverReaches_Uri == state /= "Uri"
NeverReaches_UriAppend == state /= "UriAppend"
NeverReaches_UriTrailingSlash == state /= "UriTrailingSlash"

====
