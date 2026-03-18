---- MODULE NetEntry_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"TcpConnection", "TcpListener", "TlsConnection", "UdpSocket", "UnixConnection", "UnixListener"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"TcpConnection", "TcpListener", "TlsConnection", "UdpSocket", "UnixConnection", "UnixListener"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"TcpConnection", "TlsConnection">>  \* 2 locations
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   ffi::net_tls::net_tls_do_upgrade at crates/transport/src/ffi/net_tls.rs:419:43: 424:4
\*   ffi::net_tls::net_tls_do_server_upgrade at crates/transport/src/ffi/net_tls.rs:461:43: 466:4
Transition_TcpConnection_To_TlsConnection ==
  /\ state = "TcpConnection"
  /\ state' = "TlsConnection"

Next ==
  \/ Transition_TcpConnection_To_TlsConnection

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
NeverReaches_TcpConnection == state /= "TcpConnection"
NeverReaches_TcpListener == state /= "TcpListener"
NeverReaches_TlsConnection == state /= "TlsConnection"
NeverReaches_UdpSocket == state /= "UdpSocket"
NeverReaches_UnixConnection == state /= "UnixConnection"
NeverReaches_UnixListener == state /= "UnixListener"

====
