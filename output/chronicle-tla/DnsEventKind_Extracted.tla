---- MODULE DnsEventKind_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Query", "Response"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Query", "Response"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Query", "Query">>,  \* crates/httpe/src/cq/packet_tap.rs:157:17: 157:22
  <<"Response", "Response">>  \* crates/httpe/src/cq/packet_tap.rs:157:17: 157:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cq::packet_tap::DnsEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:157:17: 157:22
Transition_Query_To_Query ==
  /\ state = "Query"
  /\ state' = "Query"

\* Extracted from:
\*   <cq::packet_tap::DnsEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:157:17: 157:22
Transition_Response_To_Response ==
  /\ state = "Response"
  /\ state' = "Response"

Next ==
  \/ Transition_Query_To_Query
  \/ Transition_Response_To_Response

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
NeverReaches_Query == state /= "Query"
NeverReaches_Response == state /= "Response"

====
