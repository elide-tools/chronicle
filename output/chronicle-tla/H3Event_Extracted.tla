---- MODULE H3Event_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"ConnectRequest", "Data", "GoAway", "Headers", "PeerSettings", "PriorityUpdate", "StreamReset", "Trailers"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"ConnectRequest", "Data", "GoAway", "Headers", "PeerSettings", "PriorityUpdate", "StreamReset", "Trailers"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"ConnectRequest", "ConnectRequest">>,  \* crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
  <<"Data", "Data">>,  \* crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
  <<"GoAway", "GoAway">>,  \* crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
  <<"Headers", "Headers">>,  \* crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
  <<"PeerSettings", "PeerSettings">>,  \* crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
  <<"PriorityUpdate", "PriorityUpdate">>,  \* crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
  <<"StreamReset", "StreamReset">>,  \* crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
  <<"Trailers", "Trailers">>  \* crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <protocol::h3::connection::H3Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
Transition_ConnectRequest_To_ConnectRequest ==
  /\ state = "ConnectRequest"
  /\ state' = "ConnectRequest"

\* Extracted from:
\*   <protocol::h3::connection::H3Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
Transition_Data_To_Data ==
  /\ state = "Data"
  /\ state' = "Data"

\* Extracted from:
\*   <protocol::h3::connection::H3Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
Transition_GoAway_To_GoAway ==
  /\ state = "GoAway"
  /\ state' = "GoAway"

\* Extracted from:
\*   <protocol::h3::connection::H3Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
Transition_Headers_To_Headers ==
  /\ state = "Headers"
  /\ state' = "Headers"

\* Extracted from:
\*   <protocol::h3::connection::H3Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
Transition_PeerSettings_To_PeerSettings ==
  /\ state = "PeerSettings"
  /\ state' = "PeerSettings"

\* Extracted from:
\*   <protocol::h3::connection::H3Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
Transition_PriorityUpdate_To_PriorityUpdate ==
  /\ state = "PriorityUpdate"
  /\ state' = "PriorityUpdate"

\* Extracted from:
\*   <protocol::h3::connection::H3Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
Transition_StreamReset_To_StreamReset ==
  /\ state = "StreamReset"
  /\ state' = "StreamReset"

\* Extracted from:
\*   <protocol::h3::connection::H3Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/connection.rs:35:17: 35:22
Transition_Trailers_To_Trailers ==
  /\ state = "Trailers"
  /\ state' = "Trailers"

Next ==
  \/ Transition_ConnectRequest_To_ConnectRequest
  \/ Transition_Data_To_Data
  \/ Transition_GoAway_To_GoAway
  \/ Transition_Headers_To_Headers
  \/ Transition_PeerSettings_To_PeerSettings
  \/ Transition_PriorityUpdate_To_PriorityUpdate
  \/ Transition_StreamReset_To_StreamReset
  \/ Transition_Trailers_To_Trailers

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
NeverReaches_ConnectRequest == state /= "ConnectRequest"
NeverReaches_Data == state /= "Data"
NeverReaches_GoAway == state /= "GoAway"
NeverReaches_Headers == state /= "Headers"
NeverReaches_PeerSettings == state /= "PeerSettings"
NeverReaches_PriorityUpdate == state /= "PriorityUpdate"
NeverReaches_StreamReset == state /= "StreamReset"
NeverReaches_Trailers == state /= "Trailers"

====
