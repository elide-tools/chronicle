---- MODULE WsFrame_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Binary", "Close", "Ping", "Pong", "Text"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Binary", "Close", "Ping", "Pong", "Text"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Binary", "Binary">>,  \* crates/httpe/src/protocol/ws/channel.rs:28:17: 28:22
  <<"Close", "Close">>,  \* 6 locations
  <<"Ping", "Ping">>,  \* crates/httpe/src/protocol/ws/channel.rs:28:17: 28:22
  <<"Ping", "Pong">>,  \* 5 locations
  <<"Pong", "Pong">>,  \* crates/httpe/src/protocol/ws/channel.rs:28:17: 28:22
  <<"Text", "Text">>  \* crates/httpe/src/protocol/ws/channel.rs:28:17: 28:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <protocol::ws::channel::WsFrame as std::clone::Clone>::clone at crates/httpe/src/protocol/ws/channel.rs:28:17: 28:22
Transition_Binary_To_Binary ==
  /\ state = "Binary"
  /\ state' = "Binary"

\* Extracted from:
\*   <protocol::ws::channel::WsFrame as std::clone::Clone>::clone at crates/httpe/src/protocol/ws/channel.rs:28:17: 28:22
\*   protocol::ws::channel::ws_recv_frame at crates/httpe/src/protocol/ws/channel.rs:231:27: 231:64
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:4001:33: 4001:70
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:4052:35: 4052:72
\*   cq::protocol::<impl cq::handler::HttpConnectionHandler>::process_h2_plaintext at crates/httpe/src/cq/protocol.rs:2899:30: 2899:67
\*   cq::protocol::<impl cq::handler::HttpConnectionHandler>::process_quic_events at crates/httpe/src/cq/protocol.rs:3912:32: 3912:69
Transition_Close_To_Close ==
  /\ state = "Close"
  /\ state' = "Close"

\* Extracted from:
\*   <protocol::ws::channel::WsFrame as std::clone::Clone>::clone at crates/httpe/src/protocol/ws/channel.rs:28:17: 28:22
Transition_Ping_To_Ping ==
  /\ state = "Ping"
  /\ state' = "Ping"

\* Extracted from:
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:3995:42: 3995:72
\*   <cq::handler::HttpConnectionHandler as elidetransport::cq::handler::CompletionHandler>::on_recv at crates/httpe/src/cq/handler.rs:4042:44: 4042:74
\*   cq::protocol::<impl cq::handler::HttpConnectionHandler>::process_h2_plaintext at crates/httpe/src/cq/protocol.rs:2880:30: 2880:60
\*   cq::protocol::<impl cq::handler::HttpConnectionHandler>::process_quic_events at crates/httpe/src/cq/protocol.rs:3891:32: 3891:62
\*   cq::ws_client::on_ws_client_recv_established at crates/httpe/src/cq/ws_client.rs:710:20: 710:50
Transition_Ping_To_Pong ==
  /\ state = "Ping"
  /\ state' = "Pong"

\* Extracted from:
\*   <protocol::ws::channel::WsFrame as std::clone::Clone>::clone at crates/httpe/src/protocol/ws/channel.rs:28:17: 28:22
Transition_Pong_To_Pong ==
  /\ state = "Pong"
  /\ state' = "Pong"

\* Extracted from:
\*   <protocol::ws::channel::WsFrame as std::clone::Clone>::clone at crates/httpe/src/protocol/ws/channel.rs:28:17: 28:22
Transition_Text_To_Text ==
  /\ state = "Text"
  /\ state' = "Text"

Next ==
  \/ Transition_Binary_To_Binary
  \/ Transition_Close_To_Close
  \/ Transition_Ping_To_Ping
  \/ Transition_Ping_To_Pong
  \/ Transition_Pong_To_Pong
  \/ Transition_Text_To_Text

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
NeverReaches_Binary == state /= "Binary"
NeverReaches_Close == state /= "Close"
NeverReaches_Ping == state /= "Ping"
NeverReaches_Pong == state /= "Pong"
NeverReaches_Text == state /= "Text"

====
