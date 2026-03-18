---- MODULE AuthResult_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Allowed", "Denied", "Error", "Excluded"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Allowed", "Denied", "Error", "Excluded"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Allowed", "Allowed">>,  \* crates/httpe/src/middleware/auth_request.rs:94:17: 94:22
  <<"Denied", "Denied">>,  \* crates/httpe/src/middleware/auth_request.rs:94:17: 94:22
  <<"Error", "Error">>,  \* crates/httpe/src/middleware/auth_request.rs:94:17: 94:22
  <<"Excluded", "Excluded">>  \* crates/httpe/src/middleware/auth_request.rs:94:17: 94:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <middleware::auth_request::AuthResult as std::clone::Clone>::clone at crates/httpe/src/middleware/auth_request.rs:94:17: 94:22
Transition_Allowed_To_Allowed ==
  /\ state = "Allowed"
  /\ state' = "Allowed"

\* Extracted from:
\*   <middleware::auth_request::AuthResult as std::clone::Clone>::clone at crates/httpe/src/middleware/auth_request.rs:94:17: 94:22
Transition_Denied_To_Denied ==
  /\ state = "Denied"
  /\ state' = "Denied"

\* Extracted from:
\*   <middleware::auth_request::AuthResult as std::clone::Clone>::clone at crates/httpe/src/middleware/auth_request.rs:94:17: 94:22
Transition_Error_To_Error ==
  /\ state = "Error"
  /\ state' = "Error"

\* Extracted from:
\*   <middleware::auth_request::AuthResult as std::clone::Clone>::clone at crates/httpe/src/middleware/auth_request.rs:94:17: 94:22
Transition_Excluded_To_Excluded ==
  /\ state = "Excluded"
  /\ state' = "Excluded"

Next ==
  \/ Transition_Allowed_To_Allowed
  \/ Transition_Denied_To_Denied
  \/ Transition_Error_To_Error
  \/ Transition_Excluded_To_Excluded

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
NeverReaches_Allowed == state /= "Allowed"
NeverReaches_Denied == state /= "Denied"
NeverReaches_Error == state /= "Error"
NeverReaches_Excluded == state /= "Excluded"

====
