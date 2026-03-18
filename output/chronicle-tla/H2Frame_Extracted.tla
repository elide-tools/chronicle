---- MODULE H2Frame_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"AltSvc", "Continuation", "Data", "GoAway", "Headers", "Origin", "Ping", "Priority", "RstStream", "Settings", "WindowUpdate"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"AltSvc", "Continuation", "Data", "GoAway", "Headers", "Origin", "Ping", "Priority", "RstStream", "Settings", "WindowUpdate"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"AltSvc", "AltSvc">>,  \* crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
  <<"Continuation", "Continuation">>,  \* crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
  <<"Data", "Data">>,  \* crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
  <<"GoAway", "GoAway">>,  \* crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
  <<"Headers", "Headers">>,  \* crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
  <<"Origin", "Origin">>,  \* crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
  <<"Ping", "Ping">>,  \* crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
  <<"Priority", "Priority">>,  \* crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
  <<"RstStream", "RstStream">>,  \* crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
  <<"Settings", "Settings">>,  \* crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
  <<"WindowUpdate", "WindowUpdate">>  \* crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <protocol::h2::frame::H2Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
Transition_AltSvc_To_AltSvc ==
  /\ state = "AltSvc"
  /\ state' = "AltSvc"

\* Extracted from:
\*   <protocol::h2::frame::H2Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
Transition_Continuation_To_Continuation ==
  /\ state = "Continuation"
  /\ state' = "Continuation"

\* Extracted from:
\*   <protocol::h2::frame::H2Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
Transition_Data_To_Data ==
  /\ state = "Data"
  /\ state' = "Data"

\* Extracted from:
\*   <protocol::h2::frame::H2Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
Transition_GoAway_To_GoAway ==
  /\ state = "GoAway"
  /\ state' = "GoAway"

\* Extracted from:
\*   <protocol::h2::frame::H2Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
Transition_Headers_To_Headers ==
  /\ state = "Headers"
  /\ state' = "Headers"

\* Extracted from:
\*   <protocol::h2::frame::H2Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
Transition_Origin_To_Origin ==
  /\ state = "Origin"
  /\ state' = "Origin"

\* Extracted from:
\*   <protocol::h2::frame::H2Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
Transition_Ping_To_Ping ==
  /\ state = "Ping"
  /\ state' = "Ping"

\* Extracted from:
\*   <protocol::h2::frame::H2Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
Transition_Priority_To_Priority ==
  /\ state = "Priority"
  /\ state' = "Priority"

\* Extracted from:
\*   <protocol::h2::frame::H2Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
Transition_RstStream_To_RstStream ==
  /\ state = "RstStream"
  /\ state' = "RstStream"

\* Extracted from:
\*   <protocol::h2::frame::H2Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
Transition_Settings_To_Settings ==
  /\ state = "Settings"
  /\ state' = "Settings"

\* Extracted from:
\*   <protocol::h2::frame::H2Frame as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/frame.rs:122:17: 122:22
Transition_WindowUpdate_To_WindowUpdate ==
  /\ state = "WindowUpdate"
  /\ state' = "WindowUpdate"

Next ==
  \/ Transition_AltSvc_To_AltSvc
  \/ Transition_Continuation_To_Continuation
  \/ Transition_Data_To_Data
  \/ Transition_GoAway_To_GoAway
  \/ Transition_Headers_To_Headers
  \/ Transition_Origin_To_Origin
  \/ Transition_Ping_To_Ping
  \/ Transition_Priority_To_Priority
  \/ Transition_RstStream_To_RstStream
  \/ Transition_Settings_To_Settings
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
NeverReaches_Continuation == state /= "Continuation"
NeverReaches_Data == state /= "Data"
NeverReaches_GoAway == state /= "GoAway"
NeverReaches_Headers == state /= "Headers"
NeverReaches_Origin == state /= "Origin"
NeverReaches_Ping == state /= "Ping"
NeverReaches_Priority == state /= "Priority"
NeverReaches_RstStream == state /= "RstStream"
NeverReaches_Settings == state /= "Settings"
NeverReaches_WindowUpdate == state /= "WindowUpdate"

====
