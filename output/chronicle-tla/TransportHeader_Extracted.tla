---- MODULE TransportHeader_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Icmp", "Tcp", "Udp"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Icmp", "Tcp", "Udp"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Icmp", "Icmp">>,  \* crates/httpe/src/cq/packet_tap.rs:171:10: 171:15
  <<"Tcp", "Tcp">>,  \* crates/httpe/src/cq/packet_tap.rs:171:10: 171:15
  <<"Udp", "Udp">>  \* crates/httpe/src/cq/packet_tap.rs:171:10: 171:15
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cq::packet_tap::TransportHeader as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:171:10: 171:15
Transition_Icmp_To_Icmp ==
  /\ state = "Icmp"
  /\ state' = "Icmp"

\* Extracted from:
\*   <cq::packet_tap::TransportHeader as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:171:10: 171:15
Transition_Tcp_To_Tcp ==
  /\ state = "Tcp"
  /\ state' = "Tcp"

\* Extracted from:
\*   <cq::packet_tap::TransportHeader as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:171:10: 171:15
Transition_Udp_To_Udp ==
  /\ state = "Udp"
  /\ state' = "Udp"

Next ==
  \/ Transition_Icmp_To_Icmp
  \/ Transition_Tcp_To_Tcp
  \/ Transition_Udp_To_Udp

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
NeverReaches_Icmp == state /= "Icmp"
NeverReaches_Tcp == state /= "Tcp"
NeverReaches_Udp == state /= "Udp"

====
