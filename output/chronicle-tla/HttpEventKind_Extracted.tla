---- MODULE HttpEventKind_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"H2Frame", "Request", "Response"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"H2Frame", "Request", "Response"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"H2Frame", "H2Frame">>,  \* crates/httpe/src/cq/packet_tap.rs:128:17: 128:22
  <<"Request", "Request">>,  \* crates/httpe/src/cq/packet_tap.rs:128:17: 128:22
  <<"Response", "Response">>  \* crates/httpe/src/cq/packet_tap.rs:128:17: 128:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cq::packet_tap::HttpEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:128:17: 128:22
Transition_H2Frame_To_H2Frame ==
  /\ state = "H2Frame"
  /\ state' = "H2Frame"

\* Extracted from:
\*   <cq::packet_tap::HttpEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:128:17: 128:22
Transition_Request_To_Request ==
  /\ state = "Request"
  /\ state' = "Request"

\* Extracted from:
\*   <cq::packet_tap::HttpEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:128:17: 128:22
Transition_Response_To_Response ==
  /\ state = "Response"
  /\ state' = "Response"

Next ==
  \/ Transition_H2Frame_To_H2Frame
  \/ Transition_Request_To_Request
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
NeverReaches_H2Frame == state /= "H2Frame"
NeverReaches_Request == state /= "Request"
NeverReaches_Response == state /= "Response"

====
