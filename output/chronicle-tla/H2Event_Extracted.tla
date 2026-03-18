---- MODULE H2Event_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"AltSvc", "Data", "GoAway", "Headers", "Origin", "PeerSettings", "StreamReset", "Trailers", "WindowUpdate"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"AltSvc", "Data", "GoAway", "Headers", "Origin", "PeerSettings", "StreamReset", "Trailers", "WindowUpdate"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"AltSvc", "AltSvc">>,  \* crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
  <<"Data", "Data">>,  \* crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
  <<"GoAway", "GoAway">>,  \* crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
  <<"Headers", "Headers">>,  \* crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
  <<"Origin", "Origin">>,  \* crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
  <<"PeerSettings", "PeerSettings">>,  \* crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
  <<"StreamReset", "StreamReset">>,  \* crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
  <<"Trailers", "Trailers">>,  \* crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
  <<"WindowUpdate", "WindowUpdate">>  \* crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <protocol::h2::connection::H2Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
Transition_AltSvc_To_AltSvc ==
  /\ state = "AltSvc"
  /\ state' = "AltSvc"

\* Extracted from:
\*   <protocol::h2::connection::H2Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
Transition_Data_To_Data ==
  /\ state = "Data"
  /\ state' = "Data"

\* Extracted from:
\*   <protocol::h2::connection::H2Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
Transition_GoAway_To_GoAway ==
  /\ state = "GoAway"
  /\ state' = "GoAway"

\* Extracted from:
\*   <protocol::h2::connection::H2Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
Transition_Headers_To_Headers ==
  /\ state = "Headers"
  /\ state' = "Headers"

\* Extracted from:
\*   <protocol::h2::connection::H2Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
Transition_Origin_To_Origin ==
  /\ state = "Origin"
  /\ state' = "Origin"

\* Extracted from:
\*   <protocol::h2::connection::H2Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
Transition_PeerSettings_To_PeerSettings ==
  /\ state = "PeerSettings"
  /\ state' = "PeerSettings"

\* Extracted from:
\*   <protocol::h2::connection::H2Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
Transition_StreamReset_To_StreamReset ==
  /\ state = "StreamReset"
  /\ state' = "StreamReset"

\* Extracted from:
\*   <protocol::h2::connection::H2Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
Transition_Trailers_To_Trailers ==
  /\ state = "Trailers"
  /\ state' = "Trailers"

\* Extracted from:
\*   <protocol::h2::connection::H2Event as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/connection.rs:42:17: 42:22
Transition_WindowUpdate_To_WindowUpdate ==
  /\ state = "WindowUpdate"
  /\ state' = "WindowUpdate"

Next ==
  \/ Transition_AltSvc_To_AltSvc
  \/ Transition_Data_To_Data
  \/ Transition_GoAway_To_GoAway
  \/ Transition_Headers_To_Headers
  \/ Transition_Origin_To_Origin
  \/ Transition_PeerSettings_To_PeerSettings
  \/ Transition_StreamReset_To_StreamReset
  \/ Transition_Trailers_To_Trailers
  \/ Transition_WindowUpdate_To_WindowUpdate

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
NeverReaches_AltSvc == state /= "AltSvc"
NeverReaches_Data == state /= "Data"
NeverReaches_GoAway == state /= "GoAway"
NeverReaches_Headers == state /= "Headers"
NeverReaches_Origin == state /= "Origin"
NeverReaches_PeerSettings == state /= "PeerSettings"
NeverReaches_StreamReset == state /= "StreamReset"
NeverReaches_Trailers == state /= "Trailers"
NeverReaches_WindowUpdate == state /= "WindowUpdate"

====
