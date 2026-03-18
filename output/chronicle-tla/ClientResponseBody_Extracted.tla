---- MODULE ClientResponseBody_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Buffered", "Empty", "Streaming"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Buffered", "Empty", "Streaming"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Buffered", "Buffered">>,  \* crates/httpe/src/ffi/client.rs:635:25: 635:64
  <<"Buffered", "Empty">>,  \* crates/httpe/src/ffi/client.rs:638:25: 638:50
  <<"Streaming", "Buffered">>,  \* crates/httpe/src/client/types.rs:175:28: 175:71
  <<"Streaming", "Empty">>  \* crates/httpe/src/client/types.rs:174:51: 174:62
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   ffi::client::http_client_response_body_read_impl at crates/httpe/src/ffi/client.rs:635:25: 635:64
Transition_Buffered_To_Buffered ==
  /\ state = "Buffered"
  /\ state' = "Buffered"

\* Extracted from:
\*   ffi::client::http_client_response_body_read_impl at crates/httpe/src/ffi/client.rs:638:25: 638:50
Transition_Buffered_To_Empty ==
  /\ state = "Buffered"
  /\ state' = "Empty"

\* Extracted from:
\*   client::types::ClientResponseBody::buffer at crates/httpe/src/client/types.rs:175:28: 175:71
Transition_Streaming_To_Buffered ==
  /\ state = "Streaming"
  /\ state' = "Buffered"

\* Extracted from:
\*   client::types::ClientResponseBody::buffer at crates/httpe/src/client/types.rs:174:51: 174:62
Transition_Streaming_To_Empty ==
  /\ state = "Streaming"
  /\ state' = "Empty"

Next ==
  \/ Transition_Buffered_To_Buffered
  \/ Transition_Buffered_To_Empty
  \/ Transition_Streaming_To_Buffered
  \/ Transition_Streaming_To_Empty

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
NeverReaches_Buffered == state /= "Buffered"
NeverReaches_Empty == state /= "Empty"
NeverReaches_Streaming == state /= "Streaming"

====
