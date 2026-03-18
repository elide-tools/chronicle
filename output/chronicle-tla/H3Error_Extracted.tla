---- MODULE H3Error_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"HeaderBlockTooLarge", "Incomplete", "Protocol", "Qpack", "UnknownFrameType", "VarInt"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"HeaderBlockTooLarge", "Incomplete", "Protocol", "Qpack", "VarInt"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"HeaderBlockTooLarge", "HeaderBlockTooLarge">>,  \* crates/httpe/src/protocol/h3/error.rs:68:17: 68:22
  <<"Incomplete", "Incomplete">>,  \* crates/httpe/src/protocol/h3/error.rs:68:17: 68:22
  <<"Protocol", "Protocol">>,  \* crates/httpe/src/protocol/h3/error.rs:68:17: 68:22
  <<"Qpack", "Qpack">>,  \* crates/httpe/src/protocol/h3/error.rs:68:17: 68:22
  <<"UnknownFrameType", "UnknownFrameType">>,  \* crates/httpe/src/protocol/h3/error.rs:68:17: 68:22
  <<"VarInt", "VarInt">>  \* crates/httpe/src/protocol/h3/error.rs:68:17: 68:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <protocol::h3::error::H3Error as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/error.rs:68:17: 68:22
Transition_HeaderBlockTooLarge_To_HeaderBlockTooLarge ==
  /\ state = "HeaderBlockTooLarge"
  /\ state' = "HeaderBlockTooLarge"

\* Extracted from:
\*   <protocol::h3::error::H3Error as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/error.rs:68:17: 68:22
Transition_Incomplete_To_Incomplete ==
  /\ state = "Incomplete"
  /\ state' = "Incomplete"

\* Extracted from:
\*   <protocol::h3::error::H3Error as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/error.rs:68:17: 68:22
Transition_Protocol_To_Protocol ==
  /\ state = "Protocol"
  /\ state' = "Protocol"

\* Extracted from:
\*   <protocol::h3::error::H3Error as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/error.rs:68:17: 68:22
Transition_Qpack_To_Qpack ==
  /\ state = "Qpack"
  /\ state' = "Qpack"

\* Extracted from:
\*   <protocol::h3::error::H3Error as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/error.rs:68:17: 68:22
Transition_UnknownFrameType_To_UnknownFrameType ==
  /\ state = "UnknownFrameType"
  /\ state' = "UnknownFrameType"

\* Extracted from:
\*   <protocol::h3::error::H3Error as std::clone::Clone>::clone at crates/httpe/src/protocol/h3/error.rs:68:17: 68:22
Transition_VarInt_To_VarInt ==
  /\ state = "VarInt"
  /\ state' = "VarInt"

Next ==
  \/ Transition_HeaderBlockTooLarge_To_HeaderBlockTooLarge
  \/ Transition_Incomplete_To_Incomplete
  \/ Transition_Protocol_To_Protocol
  \/ Transition_Qpack_To_Qpack
  \/ Transition_UnknownFrameType_To_UnknownFrameType
  \/ Transition_VarInt_To_VarInt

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
NeverReaches_HeaderBlockTooLarge == state /= "HeaderBlockTooLarge"
NeverReaches_Incomplete == state /= "Incomplete"
NeverReaches_Protocol == state /= "Protocol"
NeverReaches_Qpack == state /= "Qpack"
NeverReaches_UnknownFrameType == state /= "UnknownFrameType"
NeverReaches_VarInt == state /= "VarInt"

====
