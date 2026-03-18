---- MODULE H3Frame_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"CancelPush", "Data", "GoAway", "Headers", "MaxPushId", "PriorityUpdatePush", "PriorityUpdateRequest", "PushPromise", "Settings", "Unknown"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"CancelPush", "Data", "GoAway", "Headers", "MaxPushId", "PriorityUpdatePush", "PriorityUpdateRequest", "PushPromise", "Settings", "Unknown"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"CancelPush", "CancelPush">>,  \* crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
  <<"Data", "Data">>,  \* crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
  <<"GoAway", "GoAway">>,  \* crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
  <<"Headers", "Headers">>,  \* crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
  <<"MaxPushId", "MaxPushId">>,  \* crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
  <<"PriorityUpdatePush", "PriorityUpdatePush">>,  \* crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
  <<"PriorityUpdateRequest", "PriorityUpdateRequest">>,  \* crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
  <<"PushPromise", "PushPromise">>,  \* crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
  <<"Settings", "Settings">>,  \* crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
  <<"Unknown", "Unknown">>  \* crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <protocol::h3::frame::H3Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
Transition_CancelPush_To_CancelPush ==
  /\ state = "CancelPush"
  /\ state' = "CancelPush"

\* Extracted from:
\*   <protocol::h3::frame::H3Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
Transition_Data_To_Data ==
  /\ state = "Data"
  /\ state' = "Data"

\* Extracted from:
\*   <protocol::h3::frame::H3Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
Transition_GoAway_To_GoAway ==
  /\ state = "GoAway"
  /\ state' = "GoAway"

\* Extracted from:
\*   <protocol::h3::frame::H3Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
Transition_Headers_To_Headers ==
  /\ state = "Headers"
  /\ state' = "Headers"

\* Extracted from:
\*   <protocol::h3::frame::H3Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
Transition_MaxPushId_To_MaxPushId ==
  /\ state = "MaxPushId"
  /\ state' = "MaxPushId"

\* Extracted from:
\*   <protocol::h3::frame::H3Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
Transition_PriorityUpdatePush_To_PriorityUpdatePush ==
  /\ state = "PriorityUpdatePush"
  /\ state' = "PriorityUpdatePush"

\* Extracted from:
\*   <protocol::h3::frame::H3Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
Transition_PriorityUpdateRequest_To_PriorityUpdateRequest ==
  /\ state = "PriorityUpdateRequest"
  /\ state' = "PriorityUpdateRequest"

\* Extracted from:
\*   <protocol::h3::frame::H3Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
Transition_PushPromise_To_PushPromise ==
  /\ state = "PushPromise"
  /\ state' = "PushPromise"

\* Extracted from:
\*   <protocol::h3::frame::H3Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
Transition_Settings_To_Settings ==
  /\ state = "Settings"
  /\ state' = "Settings"

\* Extracted from:
\*   <protocol::h3::frame::H3Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/frame.rs:46:17: 46:22
Transition_Unknown_To_Unknown ==
  /\ state = "Unknown"
  /\ state' = "Unknown"

Next ==
  \/ Transition_CancelPush_To_CancelPush
  \/ Transition_Data_To_Data
  \/ Transition_GoAway_To_GoAway
  \/ Transition_Headers_To_Headers
  \/ Transition_MaxPushId_To_MaxPushId
  \/ Transition_PriorityUpdatePush_To_PriorityUpdatePush
  \/ Transition_PriorityUpdateRequest_To_PriorityUpdateRequest
  \/ Transition_PushPromise_To_PushPromise
  \/ Transition_Settings_To_Settings
  \/ Transition_Unknown_To_Unknown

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
NeverReaches_CancelPush == state /= "CancelPush"
NeverReaches_Data == state /= "Data"
NeverReaches_GoAway == state /= "GoAway"
NeverReaches_Headers == state /= "Headers"
NeverReaches_MaxPushId == state /= "MaxPushId"
NeverReaches_PriorityUpdatePush == state /= "PriorityUpdatePush"
NeverReaches_PriorityUpdateRequest == state /= "PriorityUpdateRequest"
NeverReaches_PushPromise == state /= "PushPromise"
NeverReaches_Settings == state /= "Settings"
NeverReaches_Unknown == state /= "Unknown"

====
