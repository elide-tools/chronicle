---- MODULE XFrameOptions_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Deny", "SameOrigin"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Deny", "SameOrigin"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Deny", "Deny">>,  \* crates/httpe/src/middleware/security_headers.rs:50:17: 50:22
  <<"SameOrigin", "SameOrigin">>  \* crates/httpe/src/middleware/security_headers.rs:50:17: 50:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <middleware::security_headers::XFrameOptions as std::clone::Clone>::clone at crates/httpe/src/middleware/security_headers.rs:50:17: 50:22
Transition_Deny_To_Deny ==
  /\ state = "Deny"
  /\ state' = "Deny"

\* Extracted from:
\*   <middleware::security_headers::XFrameOptions as std::clone::Clone>::clone at crates/httpe/src/middleware/security_headers.rs:50:17: 50:22
Transition_SameOrigin_To_SameOrigin ==
  /\ state = "SameOrigin"
  /\ state' = "SameOrigin"

Next ==
  \/ Transition_Deny_To_Deny
  \/ Transition_SameOrigin_To_SameOrigin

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
NeverReaches_Deny == state /= "Deny"
NeverReaches_SameOrigin == state /= "SameOrigin"

====
