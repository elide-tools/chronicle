---- MODULE SubmitResult_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Blocked", "Closed", "Full", "Submitted"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Blocked", "Closed", "Full", "Submitted"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Blocked", "Blocked">>,  \* 8 locations
  <<"Closed", "Closed">>,  \* 8 locations
  <<"Full", "Full">>,  \* 4 locations
  <<"Submitted", "Submitted">>  \* 8 locations
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   cq::outbound_handler::send_bytes_flush_once at crates/httpe/src/cq/outbound_handler.rs:1579:37: 1579:58
\*   cq::outbound_handler::send_bytes_flush_once at crates/httpe/src/cq/outbound_handler.rs:1596:39: 1596:60
\*   cq::outbound_handler::send_vectored_flush_once at crates/httpe/src/cq/outbound_handler.rs:1616:37: 1616:58
\*   cq::outbound_handler::send_vectored_flush_once at crates/httpe/src/cq/outbound_handler.rs:1632:39: 1632:60
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_bytes_with_sq_retry at crates/httpe/src/cq/outbound_handler.rs:4425:39: 4425:60
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_bytes_with_sq_retry at crates/httpe/src/cq/outbound_handler.rs:4449:41: 4449:62
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_vectored_with_sq_retry at crates/httpe/src/cq/outbound_handler.rs:4471:39: 4471:60
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_vectored_with_sq_retry at crates/httpe/src/cq/outbound_handler.rs:4492:41: 4492:62
Transition_Blocked_To_Blocked ==
  /\ state = "Blocked"
  /\ state' = "Blocked"

\* Extracted from:
\*   cq::outbound_handler::send_bytes_flush_once at crates/httpe/src/cq/outbound_handler.rs:1580:36: 1580:56
\*   cq::outbound_handler::send_bytes_flush_once at crates/httpe/src/cq/outbound_handler.rs:1597:38: 1597:58
\*   cq::outbound_handler::send_vectored_flush_once at crates/httpe/src/cq/outbound_handler.rs:1617:36: 1617:56
\*   cq::outbound_handler::send_vectored_flush_once at crates/httpe/src/cq/outbound_handler.rs:1633:38: 1633:58
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_bytes_with_sq_retry at crates/httpe/src/cq/outbound_handler.rs:4426:38: 4426:58
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_bytes_with_sq_retry at crates/httpe/src/cq/outbound_handler.rs:4450:40: 4450:60
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_vectored_with_sq_retry at crates/httpe/src/cq/outbound_handler.rs:4472:38: 4472:58
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_vectored_with_sq_retry at crates/httpe/src/cq/outbound_handler.rs:4493:40: 4493:60
Transition_Closed_To_Closed ==
  /\ state = "Closed"
  /\ state' = "Closed"

\* Extracted from:
\*   cq::outbound_handler::send_bytes_flush_once at crates/httpe/src/cq/outbound_handler.rs:1607:3: 1607:21
\*   cq::outbound_handler::send_vectored_flush_once at crates/httpe/src/cq/outbound_handler.rs:1643:3: 1643:21
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_bytes_with_sq_retry at crates/httpe/src/cq/outbound_handler.rs:4461:5: 4461:23
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_vectored_with_sq_retry at crates/httpe/src/cq/outbound_handler.rs:4503:5: 4503:23
Transition_Full_To_Full ==
  /\ state = "Full"
  /\ state' = "Full"

\* Extracted from:
\*   cq::outbound_handler::send_bytes_flush_once at crates/httpe/src/cq/outbound_handler.rs:1576:39: 1576:62
\*   cq::outbound_handler::send_bytes_flush_once at crates/httpe/src/cq/outbound_handler.rs:1594:16: 1594:39
\*   cq::outbound_handler::send_vectored_flush_once at crates/httpe/src/cq/outbound_handler.rs:1615:39: 1615:62
\*   cq::outbound_handler::send_vectored_flush_once at crates/httpe/src/cq/outbound_handler.rs:1630:16: 1630:39
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_bytes_with_sq_retry at crates/httpe/src/cq/outbound_handler.rs:4423:41: 4423:64
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_bytes_with_sq_retry at crates/httpe/src/cq/outbound_handler.rs:4447:18: 4447:41
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_vectored_with_sq_retry at crates/httpe/src/cq/outbound_handler.rs:4470:41: 4470:64
\*   cq::outbound_handler::<impl cq::handler::HttpConnectionHandler>::send_vectored_with_sq_retry at crates/httpe/src/cq/outbound_handler.rs:4490:18: 4490:41
Transition_Submitted_To_Submitted ==
  /\ state = "Submitted"
  /\ state' = "Submitted"

Next ==
  \/ Transition_Blocked_To_Blocked
  \/ Transition_Closed_To_Closed
  \/ Transition_Full_To_Full
  \/ Transition_Submitted_To_Submitted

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
NeverReaches_Blocked == state /= "Blocked"
NeverReaches_Closed == state /= "Closed"
NeverReaches_Full == state /= "Full"
NeverReaches_Submitted == state /= "Submitted"

====
