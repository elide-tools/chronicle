---- MODULE OutboundRequestBody_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Bytes", "Empty", "Stream"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Bytes", "Empty", "Stream"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Stream", "Empty">>  \* 5 locations
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::multiplex_h2_request at crates/httpe/src/cq/outbound_handler.rs:373:26: 373:52
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::multiplex_h3_request at crates/httpe/src/cq/outbound_handler.rs:521:26: 521:52
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_outbound_request_inner at crates/httpe/src/cq/outbound_handler.rs:1254:24: 1254:50
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_outbound_h2_request at crates/httpe/src/cq/outbound_handler.rs:1952:24: 1952:50
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::process_outbound_h3_event at crates/httpe/src/cq/outbound_handler.rs:5758:36: 5758:62
Transition_Stream_To_Empty ==
  /\ state = "Stream"
  /\ state' = "Empty"

Next ==
  \/ Transition_Stream_To_Empty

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
NeverReaches_Bytes == state /= "Bytes"
NeverReaches_Empty == state /= "Empty"
NeverReaches_Stream == state /= "Stream"

====
