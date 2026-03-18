---- MODULE SocksClientPhase_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"S4AwaitReply", "S5AwaitAuthResponse", "S5AwaitConnectResponse", "S5AwaitGreetingResponse"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"S4AwaitReply", "S5AwaitGreetingResponse"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"S4AwaitReply", "S4AwaitReply">>,  \* crates/httpe/src/cq/outbound_handler.rs:7457:24: 7457:71
  <<"S5AwaitAuthResponse", "S5AwaitAuthResponse">>,  \* crates/httpe/src/cq/outbound_handler.rs:7340:24: 7340:78
  <<"S5AwaitAuthResponse", "S5AwaitConnectResponse">>,  \* crates/httpe/src/cq/outbound_handler.rs:7312:26: 7312:83
  <<"S5AwaitConnectResponse", "S5AwaitConnectResponse">>,  \* crates/httpe/src/cq/outbound_handler.rs:7400:24: 7400:81
  <<"S5AwaitGreetingResponse", "S5AwaitAuthResponse">>,  \* crates/httpe/src/cq/outbound_handler.rs:7176:30: 7176:84
  <<"S5AwaitGreetingResponse", "S5AwaitConnectResponse">>,  \* crates/httpe/src/cq/outbound_handler.rs:7217:28: 7217:85
  <<"S5AwaitGreetingResponse", "S5AwaitGreetingResponse">>  \* crates/httpe/src/cq/outbound_handler.rs:7269:24: 7269:82
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_socks_proxy_handshake at crates/httpe/src/cq/outbound_handler.rs:7457:24: 7457:71
Transition_S4AwaitReply_To_S4AwaitReply ==
  /\ state = "S4AwaitReply"
  /\ state' = "S4AwaitReply"

\* Extracted from:
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_socks_proxy_handshake at crates/httpe/src/cq/outbound_handler.rs:7340:24: 7340:78
Transition_S5AwaitAuthResponse_To_S5AwaitAuthResponse ==
  /\ state = "S5AwaitAuthResponse"
  /\ state' = "S5AwaitAuthResponse"

\* Extracted from:
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_socks_proxy_handshake at crates/httpe/src/cq/outbound_handler.rs:7312:26: 7312:83
Transition_S5AwaitAuthResponse_To_S5AwaitConnectResponse ==
  /\ state = "S5AwaitAuthResponse"
  /\ state' = "S5AwaitConnectResponse"

\* Extracted from:
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_socks_proxy_handshake at crates/httpe/src/cq/outbound_handler.rs:7400:24: 7400:81
Transition_S5AwaitConnectResponse_To_S5AwaitConnectResponse ==
  /\ state = "S5AwaitConnectResponse"
  /\ state' = "S5AwaitConnectResponse"

\* Extracted from:
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_socks_proxy_handshake at crates/httpe/src/cq/outbound_handler.rs:7176:30: 7176:84
Transition_S5AwaitGreetingResponse_To_S5AwaitAuthResponse ==
  /\ state = "S5AwaitGreetingResponse"
  /\ state' = "S5AwaitAuthResponse"

\* Extracted from:
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_socks_proxy_handshake at crates/httpe/src/cq/outbound_handler.rs:7217:28: 7217:85
Transition_S5AwaitGreetingResponse_To_S5AwaitConnectResponse ==
  /\ state = "S5AwaitGreetingResponse"
  /\ state' = "S5AwaitConnectResponse"

\* Extracted from:
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::on_recv_socks_proxy_handshake at crates/httpe/src/cq/outbound_handler.rs:7269:24: 7269:82
Transition_S5AwaitGreetingResponse_To_S5AwaitGreetingResponse ==
  /\ state = "S5AwaitGreetingResponse"
  /\ state' = "S5AwaitGreetingResponse"

Next ==
  \/ Transition_S4AwaitReply_To_S4AwaitReply
  \/ Transition_S5AwaitAuthResponse_To_S5AwaitAuthResponse
  \/ Transition_S5AwaitAuthResponse_To_S5AwaitConnectResponse
  \/ Transition_S5AwaitConnectResponse_To_S5AwaitConnectResponse
  \/ Transition_S5AwaitGreetingResponse_To_S5AwaitAuthResponse
  \/ Transition_S5AwaitGreetingResponse_To_S5AwaitConnectResponse
  \/ Transition_S5AwaitGreetingResponse_To_S5AwaitGreetingResponse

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
NeverReaches_S4AwaitReply == state /= "S4AwaitReply"
NeverReaches_S5AwaitAuthResponse == state /= "S5AwaitAuthResponse"
NeverReaches_S5AwaitConnectResponse == state /= "S5AwaitConnectResponse"
NeverReaches_S5AwaitGreetingResponse == state /= "S5AwaitGreetingResponse"

====
