---- MODULE H2Error_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"FrameTooLarge", "HeaderListTooLarge", "Hpack", "Incomplete", "Io", "Protocol"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"FrameTooLarge", "HeaderListTooLarge", "Hpack", "Incomplete", "Protocol"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"FrameTooLarge", "FrameTooLarge">>,  \* crates/httpe/src/protocol/h2/error.rs:51:17: 51:22
  <<"HeaderListTooLarge", "HeaderListTooLarge">>,  \* crates/httpe/src/protocol/h2/error.rs:51:17: 51:22
  <<"Hpack", "Hpack">>,  \* crates/httpe/src/protocol/h2/error.rs:51:17: 51:22
  <<"Incomplete", "Incomplete">>,  \* crates/httpe/src/protocol/h2/error.rs:51:17: 51:22
  <<"Io", "Io">>,  \* crates/httpe/src/protocol/h2/error.rs:51:17: 51:22
  <<"Protocol", "Protocol">>  \* crates/httpe/src/protocol/h2/error.rs:51:17: 51:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <protocol::h2::error::H2Error as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/error.rs:51:17: 51:22
Transition_FrameTooLarge_To_FrameTooLarge ==
  /\ state = "FrameTooLarge"
  /\ state' = "FrameTooLarge"

\* Extracted from:
\*   <protocol::h2::error::H2Error as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/error.rs:51:17: 51:22
Transition_HeaderListTooLarge_To_HeaderListTooLarge ==
  /\ state = "HeaderListTooLarge"
  /\ state' = "HeaderListTooLarge"

\* Extracted from:
\*   <protocol::h2::error::H2Error as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/error.rs:51:17: 51:22
Transition_Hpack_To_Hpack ==
  /\ state = "Hpack"
  /\ state' = "Hpack"

\* Extracted from:
\*   <protocol::h2::error::H2Error as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/error.rs:51:17: 51:22
Transition_Incomplete_To_Incomplete ==
  /\ state = "Incomplete"
  /\ state' = "Incomplete"

\* Extracted from:
\*   <protocol::h2::error::H2Error as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/error.rs:51:17: 51:22
Transition_Io_To_Io ==
  /\ state = "Io"
  /\ state' = "Io"

\* Extracted from:
\*   <protocol::h2::error::H2Error as std::clone::Clone>::clone at crates/httpe/src/protocol/h2/error.rs:51:17: 51:22
Transition_Protocol_To_Protocol ==
  /\ state = "Protocol"
  /\ state' = "Protocol"

Next ==
  \/ Transition_FrameTooLarge_To_FrameTooLarge
  \/ Transition_HeaderListTooLarge_To_HeaderListTooLarge
  \/ Transition_Hpack_To_Hpack
  \/ Transition_Incomplete_To_Incomplete
  \/ Transition_Io_To_Io
  \/ Transition_Protocol_To_Protocol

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
NeverReaches_FrameTooLarge == state /= "FrameTooLarge"
NeverReaches_HeaderListTooLarge == state /= "HeaderListTooLarge"
NeverReaches_Hpack == state /= "Hpack"
NeverReaches_Incomplete == state /= "Incomplete"
NeverReaches_Io == state /= "Io"
NeverReaches_Protocol == state /= "Protocol"

====
