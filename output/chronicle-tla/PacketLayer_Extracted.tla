---- MODULE PacketLayer_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Connection", "Dns", "Http", "Ip", "Quic", "Tcp", "Tls", "Tunnel", "Udp"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Connection", "Dns", "Http", "Ip", "Tcp", "Tls", "Udp"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Connection", "Connection">>,  \* crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
  <<"Dns", "Dns">>,  \* crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
  <<"Http", "Http">>,  \* crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
  <<"Ip", "Ip">>,  \* crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
  <<"Quic", "Quic">>,  \* crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
  <<"Tcp", "Tcp">>,  \* crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
  <<"Tls", "Tls">>,  \* crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
  <<"Tunnel", "Tunnel">>,  \* crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
  <<"Udp", "Udp">>  \* crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cq::packet_tap::PacketLayer as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
Transition_Connection_To_Connection ==
  /\ state = "Connection"
  /\ state' = "Connection"

\* Extracted from:
\*   <cq::packet_tap::PacketLayer as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
Transition_Dns_To_Dns ==
  /\ state = "Dns"
  /\ state' = "Dns"

\* Extracted from:
\*   <cq::packet_tap::PacketLayer as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
Transition_Http_To_Http ==
  /\ state = "Http"
  /\ state' = "Http"

\* Extracted from:
\*   <cq::packet_tap::PacketLayer as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
Transition_Ip_To_Ip ==
  /\ state = "Ip"
  /\ state' = "Ip"

\* Extracted from:
\*   <cq::packet_tap::PacketLayer as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
Transition_Quic_To_Quic ==
  /\ state = "Quic"
  /\ state' = "Quic"

\* Extracted from:
\*   <cq::packet_tap::PacketLayer as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
Transition_Tcp_To_Tcp ==
  /\ state = "Tcp"
  /\ state' = "Tcp"

\* Extracted from:
\*   <cq::packet_tap::PacketLayer as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
Transition_Tls_To_Tls ==
  /\ state = "Tls"
  /\ state' = "Tls"

\* Extracted from:
\*   <cq::packet_tap::PacketLayer as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
Transition_Tunnel_To_Tunnel ==
  /\ state = "Tunnel"
  /\ state' = "Tunnel"

\* Extracted from:
\*   <cq::packet_tap::PacketLayer as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:254:17: 254:22
Transition_Udp_To_Udp ==
  /\ state = "Udp"
  /\ state' = "Udp"

Next ==
  \/ Transition_Connection_To_Connection
  \/ Transition_Dns_To_Dns
  \/ Transition_Http_To_Http
  \/ Transition_Ip_To_Ip
  \/ Transition_Quic_To_Quic
  \/ Transition_Tcp_To_Tcp
  \/ Transition_Tls_To_Tls
  \/ Transition_Tunnel_To_Tunnel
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
NeverReaches_Connection == state /= "Connection"
NeverReaches_Dns == state /= "Dns"
NeverReaches_Http == state /= "Http"
NeverReaches_Ip == state /= "Ip"
NeverReaches_Quic == state /= "Quic"
NeverReaches_Tcp == state /= "Tcp"
NeverReaches_Tls == state /= "Tls"
NeverReaches_Tunnel == state /= "Tunnel"
NeverReaches_Udp == state /= "Udp"

====
