---- MODULE ProxyResponseBody_Extracted ----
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
  <<"Buffered", "Buffered">>,  \* crates/httpe/src/ffi/proxy_dispatch.rs:259:21: 259:59
  <<"Buffered", "Empty">>  \* crates/httpe/src/ffi/proxy_dispatch.rs:262:21: 262:45
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   ffi::proxy_dispatch::proxy_forward_response_body_read_impl at crates/httpe/src/ffi/proxy_dispatch.rs:259:21: 259:59
Transition_Buffered_To_Buffered ==
  /\ state = "Buffered"
  /\ state' = "Buffered"

\* Extracted from:
\*   ffi::proxy_dispatch::proxy_forward_response_body_read_impl at crates/httpe/src/ffi/proxy_dispatch.rs:262:21: 262:45
Transition_Buffered_To_Empty ==
  /\ state = "Buffered"
  /\ state' = "Empty"

Next ==
  \/ Transition_Buffered_To_Buffered
  \/ Transition_Buffered_To_Empty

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
