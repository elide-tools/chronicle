---- MODULE DeadlineKey_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"DnsQuery", "H1StreamingBody", "H2StreamBody", "KeepaliveIdle", "OutboundBody", "OutboundConnection", "ProxyBodyUpload", "ProxyProtocol", "RequestBody", "SlowlorisHeader", "SocksHandshake", "TlsHandshake", "TunnelIdle", "WsClosing", "WsIdle"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"DnsQuery", "H1StreamingBody", "H2StreamBody", "KeepaliveIdle", "OutboundBody", "OutboundConnection", "ProxyBodyUpload", "ProxyProtocol", "RequestBody", "SlowlorisHeader", "SocksHandshake", "TlsHandshake", "TunnelIdle", "WsClosing", "WsIdle"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"DnsQuery", "DnsQuery">>  \* 2 locations
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_timeout at crates/httpe/src/cq/handler.rs:5903:17: 5903:48
\*   cq::handler::HttpConnectionHandler::handle_sweep_timeout at crates/httpe/src/cq/handler.rs:6779:19: 6779:50
Transition_DnsQuery_To_DnsQuery ==
  /\ state = "DnsQuery"
  /\ state' = "DnsQuery"

Next ==
  \/ Transition_DnsQuery_To_DnsQuery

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
NeverReaches_DnsQuery == state /= "DnsQuery"
NeverReaches_H1StreamingBody == state /= "H1StreamingBody"
NeverReaches_H2StreamBody == state /= "H2StreamBody"
NeverReaches_KeepaliveIdle == state /= "KeepaliveIdle"
NeverReaches_OutboundBody == state /= "OutboundBody"
NeverReaches_OutboundConnection == state /= "OutboundConnection"
NeverReaches_ProxyBodyUpload == state /= "ProxyBodyUpload"
NeverReaches_ProxyProtocol == state /= "ProxyProtocol"
NeverReaches_RequestBody == state /= "RequestBody"
NeverReaches_SlowlorisHeader == state /= "SlowlorisHeader"
NeverReaches_SocksHandshake == state /= "SocksHandshake"
NeverReaches_TlsHandshake == state /= "TlsHandshake"
NeverReaches_TunnelIdle == state /= "TunnelIdle"
NeverReaches_WsClosing == state /= "WsClosing"
NeverReaches_WsIdle == state /= "WsIdle"

====
