---- MODULE AccessLogFormat_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Combined", "Common", "Custom", "Json"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Combined", "Common", "Custom", "Json"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Combined", "Combined">>,  \* crates/httpe/src/server/config.rs:1232:17: 1232:22
  <<"Common", "Common">>,  \* crates/httpe/src/server/config.rs:1232:17: 1232:22
  <<"Custom", "Custom">>,  \* crates/httpe/src/server/config.rs:1232:17: 1232:22
  <<"Json", "Json">>  \* crates/httpe/src/server/config.rs:1232:17: 1232:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <server::config::AccessLogFormat as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1232:17: 1232:22
Transition_Combined_To_Combined ==
  /\ state = "Combined"
  /\ state' = "Combined"

\* Extracted from:
\*   <server::config::AccessLogFormat as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1232:17: 1232:22
Transition_Common_To_Common ==
  /\ state = "Common"
  /\ state' = "Common"

\* Extracted from:
\*   <server::config::AccessLogFormat as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1232:17: 1232:22
Transition_Custom_To_Custom ==
  /\ state = "Custom"
  /\ state' = "Custom"

\* Extracted from:
\*   <server::config::AccessLogFormat as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1232:17: 1232:22
Transition_Json_To_Json ==
  /\ state = "Json"
  /\ state' = "Json"

Next ==
  \/ Transition_Combined_To_Combined
  \/ Transition_Common_To_Common
  \/ Transition_Custom_To_Custom
  \/ Transition_Json_To_Json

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
NeverReaches_Combined == state /= "Combined"
NeverReaches_Common == state /= "Common"
NeverReaches_Custom == state /= "Custom"
NeverReaches_Json == state /= "Json"

====
