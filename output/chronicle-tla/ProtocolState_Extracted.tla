---- MODULE ProtocolState_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"MitmTlsHandshaking", "PlainConnectTunnel", "PlainH1", "PlainH2", "PlainWs", "PlainWsProxy", "ProxyProtocolAwait", "SocksHandshake", "TlsConnectTunnel", "TlsH1", "TlsH2", "TlsHandshaking", "TlsWs", "TlsWsProxy", "WsClosing"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"MitmTlsHandshaking", "PlainH1", "ProxyProtocolAwait", "SocksHandshake", "TlsH1", "TlsHandshaking", "WsClosing"}

\* Terminal states (appear as targets but never as transition sources)
TerminalStates == {"PlainConnectTunnel", "PlainH2", "PlainWs", "PlainWsProxy", "TlsConnectTunnel", "TlsH2", "TlsWs", "TlsWsProxy"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"MitmTlsHandshaking", "PlainH1">>,  \* crates/httpe/src/cq/handler.rs:4273:15: 4276:16
  <<"MitmTlsHandshaking", "TlsH1">>,  \* crates/httpe/src/cq/handler.rs:4289:31: 4294:16
  <<"PlainH1", "PlainConnectTunnel">>,  \* crates/httpe/src/cq/handler.rs:6983:11: 6983:64
  <<"PlainH1", "PlainH1">>,  \* crates/httpe/src/cq/handler.rs:1088:29: 1088:74
  <<"PlainH1", "PlainWs">>,  \* crates/httpe/src/cq/handler.rs:4510:31: 4513:16
  <<"PlainH1", "PlainWsProxy">>,  \* crates/httpe/src/cq/outbound_handler.rs:2707:39: 2709:24
  <<"ProxyProtocolAwait", "PlainH1">>,  \* 2 locations
  <<"ProxyProtocolAwait", "TlsHandshaking">>,  \* crates/httpe/src/cq/handler.rs:2823:39: 2826:24
  <<"TlsH1", "TlsConnectTunnel">>,  \* crates/httpe/src/cq/handler.rs:6987:14: 6991:10
  <<"TlsH1", "TlsWs">>,  \* crates/httpe/src/cq/handler.rs:4518:31: 4523:16
  <<"TlsH1", "TlsWsProxy">>,  \* crates/httpe/src/cq/outbound_handler.rs:2714:39: 2718:24
  <<"TlsHandshaking", "PlainH1">>,  \* 2 locations
  <<"TlsHandshaking", "PlainH2">>,  \* crates/httpe/src/cq/handler.rs:3321:37: 3324:22
  <<"TlsHandshaking", "TlsH1">>,  \* 2 locations
  <<"TlsHandshaking", "TlsH2">>  \* 2 locations
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:4273:15: 4276:16
Transition_MitmTlsHandshaking_To_PlainH1 ==
  /\ state = "MitmTlsHandshaking"
  /\ state' = "PlainH1"

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:4289:31: 4294:16
Transition_MitmTlsHandshaking_To_TlsH1 ==
  /\ state = "MitmTlsHandshaking"
  /\ state' = "TlsH1"

\* Extracted from:
\*   cq::handler::HttpConnectionHandler::setup_blind_tunnel at crates/httpe/src/cq/handler.rs:6983:11: 6983:64
Transition_PlainH1_To_PlainConnectTunnel ==
  /\ state = "PlainH1"
  /\ state' = "PlainConnectTunnel"

\* Extracted from:
\*   cq::handler::HttpConnectionHandler::extract_idle_connections at crates/httpe/src/cq/handler.rs:1088:29: 1088:74
Transition_PlainH1_To_PlainH1 ==
  /\ state = "PlainH1"
  /\ state' = "PlainH1"

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:4510:31: 4513:16
Transition_PlainH1_To_PlainWs ==
  /\ state = "PlainH1"
  /\ state' = "PlainWs"

\* Extracted from:
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_outbound at crates/httpe/src/cq/outbound_handler.rs:2707:39: 2709:24
Transition_PlainH1_To_PlainWsProxy ==
  /\ state = "PlainH1"
  /\ state' = "PlainWsProxy"

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:2804:19: 2807:20
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:2848:35: 2848:80
Transition_ProxyProtocolAwait_To_PlainH1 ==
  /\ state = "ProxyProtocolAwait"
  /\ state' = "PlainH1"

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:2823:39: 2826:24
Transition_ProxyProtocolAwait_To_TlsHandshaking ==
  /\ state = "ProxyProtocolAwait"
  /\ state' = "TlsHandshaking"

\* Extracted from:
\*   cq::handler::HttpConnectionHandler::setup_blind_tunnel at crates/httpe/src/cq/handler.rs:6987:14: 6991:10
Transition_TlsH1_To_TlsConnectTunnel ==
  /\ state = "TlsH1"
  /\ state' = "TlsConnectTunnel"

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:4518:31: 4523:16
Transition_TlsH1_To_TlsWs ==
  /\ state = "TlsH1"
  /\ state' = "TlsWs"

\* Extracted from:
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_outbound at crates/httpe/src/cq/outbound_handler.rs:2714:39: 2718:24
Transition_TlsH1_To_TlsWsProxy ==
  /\ state = "TlsH1"
  /\ state' = "TlsWsProxy"

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:3293:15: 3296:16
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:3439:37: 3439:82
Transition_TlsHandshaking_To_PlainH1 ==
  /\ state = "TlsHandshaking"
  /\ state' = "PlainH1"

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:3321:37: 3324:22
Transition_TlsHandshaking_To_PlainH2 ==
  /\ state = "TlsHandshaking"
  /\ state' = "PlainH2"

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:3484:37: 3489:22
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:3547:33: 3552:18
Transition_TlsHandshaking_To_TlsH1 ==
  /\ state = "TlsHandshaking"
  /\ state' = "TlsH1"

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:3357:37: 3362:22
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:3398:33: 3403:18
Transition_TlsHandshaking_To_TlsH2 ==
  /\ state = "TlsHandshaking"
  /\ state' = "TlsH2"

Next ==
  \/ Transition_MitmTlsHandshaking_To_PlainH1
  \/ Transition_MitmTlsHandshaking_To_TlsH1
  \/ Transition_PlainH1_To_PlainConnectTunnel
  \/ Transition_PlainH1_To_PlainH1
  \/ Transition_PlainH1_To_PlainWs
  \/ Transition_PlainH1_To_PlainWsProxy
  \/ Transition_ProxyProtocolAwait_To_PlainH1
  \/ Transition_ProxyProtocolAwait_To_TlsHandshaking
  \/ Transition_TlsH1_To_TlsConnectTunnel
  \/ Transition_TlsH1_To_TlsWs
  \/ Transition_TlsH1_To_TlsWsProxy
  \/ Transition_TlsHandshaking_To_PlainH1
  \/ Transition_TlsHandshaking_To_PlainH2
  \/ Transition_TlsHandshaking_To_TlsH1
  \/ Transition_TlsHandshaking_To_TlsH2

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
NeverReaches_MitmTlsHandshaking == state /= "MitmTlsHandshaking"
NeverReaches_PlainConnectTunnel == state /= "PlainConnectTunnel"
NeverReaches_PlainH1 == state /= "PlainH1"
NeverReaches_PlainH2 == state /= "PlainH2"
NeverReaches_PlainWs == state /= "PlainWs"
NeverReaches_PlainWsProxy == state /= "PlainWsProxy"
NeverReaches_ProxyProtocolAwait == state /= "ProxyProtocolAwait"
NeverReaches_SocksHandshake == state /= "SocksHandshake"
NeverReaches_TlsConnectTunnel == state /= "TlsConnectTunnel"
NeverReaches_TlsH1 == state /= "TlsH1"
NeverReaches_TlsH2 == state /= "TlsH2"
NeverReaches_TlsHandshaking == state /= "TlsHandshaking"
NeverReaches_TlsWs == state /= "TlsWs"
NeverReaches_TlsWsProxy == state /= "TlsWsProxy"
NeverReaches_WsClosing == state /= "WsClosing"

====
