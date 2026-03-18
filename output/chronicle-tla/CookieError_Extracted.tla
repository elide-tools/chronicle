---- MODULE CookieError_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"DomainLimitExceeded", "EmptyName", "InvalidDomain", "TooLarge", "TotalLimitExceeded"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"EmptyName", "TooLarge"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"DomainLimitExceeded", "DomainLimitExceeded">>,  \* crates/httpe/src/cookie/cookie.rs:109:17: 109:22
  <<"EmptyName", "EmptyName">>,  \* crates/httpe/src/cookie/cookie.rs:109:17: 109:22
  <<"InvalidDomain", "InvalidDomain">>,  \* crates/httpe/src/cookie/cookie.rs:109:17: 109:22
  <<"TooLarge", "TooLarge">>,  \* crates/httpe/src/cookie/cookie.rs:109:17: 109:22
  <<"TotalLimitExceeded", "TotalLimitExceeded">>  \* crates/httpe/src/cookie/cookie.rs:109:17: 109:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cookie::cookie::CookieError as std::clone::Clone>::clone at crates/httpe/src/cookie/cookie.rs:109:17: 109:22
Transition_DomainLimitExceeded_To_DomainLimitExceeded ==
  /\ state = "DomainLimitExceeded"
  /\ state' = "DomainLimitExceeded"

\* Extracted from:
\*   <cookie::cookie::CookieError as std::clone::Clone>::clone at crates/httpe/src/cookie/cookie.rs:109:17: 109:22
Transition_EmptyName_To_EmptyName ==
  /\ state = "EmptyName"
  /\ state' = "EmptyName"

\* Extracted from:
\*   <cookie::cookie::CookieError as std::clone::Clone>::clone at crates/httpe/src/cookie/cookie.rs:109:17: 109:22
Transition_InvalidDomain_To_InvalidDomain ==
  /\ state = "InvalidDomain"
  /\ state' = "InvalidDomain"

\* Extracted from:
\*   <cookie::cookie::CookieError as std::clone::Clone>::clone at crates/httpe/src/cookie/cookie.rs:109:17: 109:22
Transition_TooLarge_To_TooLarge ==
  /\ state = "TooLarge"
  /\ state' = "TooLarge"

\* Extracted from:
\*   <cookie::cookie::CookieError as std::clone::Clone>::clone at crates/httpe/src/cookie/cookie.rs:109:17: 109:22
Transition_TotalLimitExceeded_To_TotalLimitExceeded ==
  /\ state = "TotalLimitExceeded"
  /\ state' = "TotalLimitExceeded"

Next ==
  \/ Transition_DomainLimitExceeded_To_DomainLimitExceeded
  \/ Transition_EmptyName_To_EmptyName
  \/ Transition_InvalidDomain_To_InvalidDomain
  \/ Transition_TooLarge_To_TooLarge
  \/ Transition_TotalLimitExceeded_To_TotalLimitExceeded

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
NeverReaches_DomainLimitExceeded == state /= "DomainLimitExceeded"
NeverReaches_EmptyName == state /= "EmptyName"
NeverReaches_InvalidDomain == state /= "InvalidDomain"
NeverReaches_TooLarge == state /= "TooLarge"
NeverReaches_TotalLimitExceeded == state /= "TotalLimitExceeded"

====
