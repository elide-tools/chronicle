---- MODULE ProxyRuleMatch_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"HostGlob", "Pattern", "Structured"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"HostGlob", "Pattern", "Structured"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"HostGlob", "HostGlob">>,  \* crates/httpe/src/proxy/intercept.rs:267:17: 267:22
  <<"Pattern", "Pattern">>,  \* crates/httpe/src/server/config.rs:1550:17: 1550:22
  <<"Structured", "Structured">>  \* 2 locations
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <proxy::intercept::ProxyRuleMatch as std::clone::Clone>::clone at crates/httpe/src/proxy/intercept.rs:267:17: 267:22
Transition_HostGlob_To_HostGlob ==
  /\ state = "HostGlob"
  /\ state' = "HostGlob"

\* Extracted from:
\*   <server::config::ProxyRuleMatch as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1550:17: 1550:22
Transition_Pattern_To_Pattern ==
  /\ state = "Pattern"
  /\ state' = "Pattern"

\* Extracted from:
\*   <server::config::ProxyRuleMatch as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1550:17: 1550:22
\*   <proxy::intercept::ProxyRuleMatch as std::clone::Clone>::clone at crates/httpe/src/proxy/intercept.rs:267:17: 267:22
Transition_Structured_To_Structured ==
  /\ state = "Structured"
  /\ state' = "Structured"

Next ==
  \/ Transition_HostGlob_To_HostGlob
  \/ Transition_Pattern_To_Pattern
  \/ Transition_Structured_To_Structured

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
NeverReaches_HostGlob == state /= "HostGlob"
NeverReaches_Pattern == state /= "Pattern"
NeverReaches_Structured == state /= "Structured"

====
