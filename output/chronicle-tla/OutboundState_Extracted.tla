---- MODULE OutboundState_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Connecting", "FastCgiActive", "H1Active", "H2Active", "H3Active", "Idle", "SocksProxyHandshaking", "TlsHandshaking", "UpstreamProxyHandshaking", "WsEstablished", "WsHandshake"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Connecting", "FastCgiActive", "H1Active", "H2Active", "H3Active", "Idle", "WsHandshake"}

\* Terminal states (appear as targets but never as transition sources)
TerminalStates == {"UpstreamProxyHandshaking", "WsEstablished"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Connecting", "H1Active">>,  \* crates/httpe/src/cq/handler.rs:5223:11: 5257:12
  <<"Connecting", "SocksProxyHandshaking">>,  \* crates/httpe/src/cq/handler.rs:5533:11: 5544:12
  <<"Connecting", "TlsHandshaking">>,  \* crates/httpe/src/cq/handler.rs:5108:17: 5117:18
  <<"Connecting", "UpstreamProxyHandshaking">>,  \* crates/httpe/src/cq/handler.rs:5395:11: 5403:12
  <<"FastCgiActive", "Idle">>,  \* crates/httpe/src/cq/fastcgi.rs:569:13: 572:14
  <<"H1Active", "H1Active">>,  \* 4 locations
  <<"H1Active", "Idle">>,  \* 4 locations
  <<"SocksProxyHandshaking", "SocksProxyHandshaking">>,  \* 7 locations
  <<"TlsHandshaking", "H1Active">>,  \* crates/httpe/src/cq/outbound_handler.rs:2418:19: 2452:20
  <<"WsHandshake", "WsEstablished">>  \* crates/httpe/src/cq/ws_client.rs:632:8: 641:4
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_connect at crates/httpe/src/cq/handler.rs:5223:11: 5257:12
Transition_Connecting_To_H1Active ==
  /\ state = "Connecting"
  /\ state' = "H1Active"

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_connect at crates/httpe/src/cq/handler.rs:5533:11: 5544:12
Transition_Connecting_To_SocksProxyHandshaking ==
  /\ state = "Connecting"
  /\ state' = "SocksProxyHandshaking"

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_connect at crates/httpe/src/cq/handler.rs:5108:17: 5117:18
Transition_Connecting_To_TlsHandshaking ==
  /\ state = "Connecting"
  /\ state' = "TlsHandshaking"

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_connect at crates/httpe/src/cq/handler.rs:5395:11: 5403:12
Transition_Connecting_To_UpstreamProxyHandshaking ==
  /\ state = "Connecting"
  /\ state' = "UpstreamProxyHandshaking"

\* Extracted from:
\*   cq::fastcgi::<impl cq::handler::HttpConnectionHandler>::fire_fastcgi_completion at crates/httpe/src/cq/fastcgi.rs:569:13: 572:14
Transition_FastCgiActive_To_Idle ==
  /\ state = "FastCgiActive"
  /\ state' = "Idle"

\* Extracted from:
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_outbound at crates/httpe/src/cq/outbound_handler.rs:2118:25: 2124:12
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_outbound at crates/httpe/src/cq/outbound_handler.rs:2135:27: 2141:14
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::try_redirect_or_complete at crates/httpe/src/cq/outbound_handler.rs:4989:23: 4995:12
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::try_redirect_or_complete at crates/httpe/src/cq/outbound_handler.rs:5048:21: 5054:10
Transition_H1Active_To_H1Active ==
  /\ state = "H1Active"
  /\ state' = "H1Active"

\* Extracted from:
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::try_redirect_or_complete at crates/httpe/src/cq/outbound_handler.rs:4835:51: 4835:91
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::try_redirect_or_complete at crates/httpe/src/cq/outbound_handler.rs:4937:17: 4940:18
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::try_redirect_or_complete at crates/httpe/src/cq/outbound_handler.rs:5116:13: 5119:14
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::fire_outbound_completion at crates/httpe/src/cq/outbound_handler.rs:5395:47: 5395:87
Transition_H1Active_To_Idle ==
  /\ state = "H1Active"
  /\ state' = "Idle"

\* Extracted from:
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_socks_proxy_handshake at crates/httpe/src/cq/outbound_handler.rs:7259:15: 7270:16
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_socks_proxy_handshake at crates/httpe/src/cq/outbound_handler.rs:7166:21: 7177:22
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_socks_proxy_handshake at crates/httpe/src/cq/outbound_handler.rs:7207:19: 7218:20
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_socks_proxy_handshake at crates/httpe/src/cq/outbound_handler.rs:7330:15: 7341:16
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_socks_proxy_handshake at crates/httpe/src/cq/outbound_handler.rs:7302:17: 7313:18
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_socks_proxy_handshake at crates/httpe/src/cq/outbound_handler.rs:7390:15: 7401:16
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_socks_proxy_handshake at crates/httpe/src/cq/outbound_handler.rs:7447:15: 7458:16
Transition_SocksProxyHandshaking_To_SocksProxyHandshaking ==
  /\ state = "SocksProxyHandshaking"
  /\ state' = "SocksProxyHandshaking"

\* Extracted from:
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_outbound at crates/httpe/src/cq/outbound_handler.rs:2418:19: 2452:20
Transition_TlsHandshaking_To_H1Active ==
  /\ state = "TlsHandshaking"
  /\ state' = "H1Active"

\* Extracted from:
\*   cq::ws_client::on_ws_client_recv_handshake at crates/httpe/src/cq/ws_client.rs:632:8: 641:4
Transition_WsHandshake_To_WsEstablished ==
  /\ state = "WsHandshake"
  /\ state' = "WsEstablished"

Next ==
  \/ Transition_Connecting_To_H1Active
  \/ Transition_Connecting_To_SocksProxyHandshaking
  \/ Transition_Connecting_To_TlsHandshaking
  \/ Transition_Connecting_To_UpstreamProxyHandshaking
  \/ Transition_FastCgiActive_To_Idle
  \/ Transition_H1Active_To_H1Active
  \/ Transition_H1Active_To_Idle
  \/ Transition_SocksProxyHandshaking_To_SocksProxyHandshaking
  \/ Transition_TlsHandshaking_To_H1Active
  \/ Transition_WsHandshake_To_WsEstablished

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
NeverReaches_Connecting == state /= "Connecting"
NeverReaches_FastCgiActive == state /= "FastCgiActive"
NeverReaches_H1Active == state /= "H1Active"
NeverReaches_H2Active == state /= "H2Active"
NeverReaches_H3Active == state /= "H3Active"
NeverReaches_Idle == state /= "Idle"
NeverReaches_SocksProxyHandshaking == state /= "SocksProxyHandshaking"
NeverReaches_TlsHandshaking == state /= "TlsHandshaking"
NeverReaches_UpstreamProxyHandshaking == state /= "UpstreamProxyHandshaking"
NeverReaches_WsEstablished == state /= "WsEstablished"
NeverReaches_WsHandshake == state /= "WsHandshake"

====
