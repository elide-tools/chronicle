---- MODULE HashKey_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"ClientIp", "Cookie", "Header", "UrlPath"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"ClientIp", "UrlPath"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"ClientIp", "ClientIp">>,  \* crates/httpe/src/proxy/reverse.rs:177:17: 177:22
  <<"Cookie", "Cookie">>,  \* crates/httpe/src/proxy/reverse.rs:177:17: 177:22
  <<"Header", "Header">>,  \* crates/httpe/src/proxy/reverse.rs:177:17: 177:22
  <<"UrlPath", "UrlPath">>  \* crates/httpe/src/proxy/reverse.rs:177:17: 177:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <proxy::reverse::HashKey as std::clone::Clone>::clone at crates/httpe/src/proxy/reverse.rs:177:17: 177:22
Transition_ClientIp_To_ClientIp ==
  /\ state = "ClientIp"
  /\ state' = "ClientIp"

\* Extracted from:
\*   <proxy::reverse::HashKey as std::clone::Clone>::clone at crates/httpe/src/proxy/reverse.rs:177:17: 177:22
Transition_Cookie_To_Cookie ==
  /\ state = "Cookie"
  /\ state' = "Cookie"

\* Extracted from:
\*   <proxy::reverse::HashKey as std::clone::Clone>::clone at crates/httpe/src/proxy/reverse.rs:177:17: 177:22
Transition_Header_To_Header ==
  /\ state = "Header"
  /\ state' = "Header"

\* Extracted from:
\*   <proxy::reverse::HashKey as std::clone::Clone>::clone at crates/httpe/src/proxy/reverse.rs:177:17: 177:22
Transition_UrlPath_To_UrlPath ==
  /\ state = "UrlPath"
  /\ state' = "UrlPath"

Next ==
  \/ Transition_ClientIp_To_ClientIp
  \/ Transition_Cookie_To_Cookie
  \/ Transition_Header_To_Header
  \/ Transition_UrlPath_To_UrlPath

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
NeverReaches_ClientIp == state /= "ClientIp"
NeverReaches_Cookie == state /= "Cookie"
NeverReaches_Header == state /= "Header"
NeverReaches_UrlPath == state /= "UrlPath"

====
