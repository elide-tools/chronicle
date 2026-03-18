---- MODULE L4Phase_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Connecting", "PlainRelay", "ProxyProtocolAwait", "SniPeek", "SpliceRelay", "TlsHandshaking", "TlsRelay"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Connecting", "PlainRelay", "ProxyProtocolAwait", "SniPeek", "SpliceRelay", "TlsHandshaking", "TlsRelay"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Connecting", "Connecting">>,  \* crates/httpe/src/l4/handler.rs:463:22: 463:58
  <<"PlainRelay", "PlainRelay">>,  \* crates/httpe/src/l4/handler.rs:571:22: 571:61
  <<"ProxyProtocolAwait", "Connecting">>,  \* crates/httpe/src/l4/handler.rs:655:34: 657:22
  <<"ProxyProtocolAwait", "ProxyProtocolAwait">>,  \* 4 locations
  <<"ProxyProtocolAwait", "SniPeek">>,  \* crates/httpe/src/l4/handler.rs:640:32: 640:65
  <<"SniPeek", "Connecting">>,  \* 3 locations
  <<"SniPeek", "SniPeek">>,  \* 7 locations
  <<"SpliceRelay", "SpliceRelay">>,  \* crates/httpe/src/l4/handler.rs:584:22: 588:10
  <<"TlsHandshaking", "Connecting">>,  \* crates/httpe/src/l4/handler.rs:541:24: 543:12
  <<"TlsHandshaking", "TlsHandshaking">>,  \* 2 locations
  <<"TlsRelay", "TlsRelay">>  \* 2 locations
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:463:22: 463:58
Transition_Connecting_To_Connecting ==
  /\ state = "Connecting"
  /\ state' = "Connecting"

\* Extracted from:
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:571:22: 571:61
Transition_PlainRelay_To_PlainRelay ==
  /\ state = "PlainRelay"
  /\ state' = "PlainRelay"

\* Extracted from:
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:655:34: 657:22
Transition_ProxyProtocolAwait_To_Connecting ==
  /\ state = "ProxyProtocolAwait"
  /\ state' = "Connecting"

\* Extracted from:
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:672:26: 672:67
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:660:34: 660:75
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:666:28: 666:69
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:676:26: 676:67
Transition_ProxyProtocolAwait_To_ProxyProtocolAwait ==
  /\ state = "ProxyProtocolAwait"
  /\ state' = "ProxyProtocolAwait"

\* Extracted from:
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:640:32: 640:65
Transition_ProxyProtocolAwait_To_SniPeek ==
  /\ state = "ProxyProtocolAwait"
  /\ state' = "SniPeek"

\* Extracted from:
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:386:30: 386:71
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:411:32: 411:73
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:437:30: 437:71
Transition_SniPeek_To_Connecting ==
  /\ state = "SniPeek"
  /\ state' = "Connecting"

\* Extracted from:
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:390:30: 390:54
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:394:28: 394:52
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:414:32: 414:56
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:418:30: 418:54
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:423:28: 423:52
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:440:30: 440:54
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:444:28: 444:52
Transition_SniPeek_To_SniPeek ==
  /\ state = "SniPeek"
  /\ state' = "SniPeek"

\* Extracted from:
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:584:22: 588:10
Transition_SpliceRelay_To_SpliceRelay ==
  /\ state = "SpliceRelay"
  /\ state' = "SpliceRelay"

\* Extracted from:
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:541:24: 543:12
Transition_TlsHandshaking_To_Connecting ==
  /\ state = "TlsHandshaking"
  /\ state' = "Connecting"

\* Extracted from:
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:534:24: 534:69
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:563:24: 563:69
Transition_TlsHandshaking_To_TlsHandshaking ==
  /\ state = "TlsHandshaking"
  /\ state' = "TlsHandshaking"

\* Extracted from:
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:606:26: 610:14
\*   l4::handler::L4ConnectionHandler::on_recv at crates/httpe/src/l4/handler.rs:615:22: 619:10
Transition_TlsRelay_To_TlsRelay ==
  /\ state = "TlsRelay"
  /\ state' = "TlsRelay"

Next ==
  \/ Transition_Connecting_To_Connecting
  \/ Transition_PlainRelay_To_PlainRelay
  \/ Transition_ProxyProtocolAwait_To_Connecting
  \/ Transition_ProxyProtocolAwait_To_ProxyProtocolAwait
  \/ Transition_ProxyProtocolAwait_To_SniPeek
  \/ Transition_SniPeek_To_Connecting
  \/ Transition_SniPeek_To_SniPeek
  \/ Transition_SpliceRelay_To_SpliceRelay
  \/ Transition_TlsHandshaking_To_Connecting
  \/ Transition_TlsHandshaking_To_TlsHandshaking
  \/ Transition_TlsRelay_To_TlsRelay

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
NeverReaches_Connecting == state /= "Connecting"
NeverReaches_PlainRelay == state /= "PlainRelay"
NeverReaches_ProxyProtocolAwait == state /= "ProxyProtocolAwait"
NeverReaches_SniPeek == state /= "SniPeek"
NeverReaches_SpliceRelay == state /= "SpliceRelay"
NeverReaches_TlsHandshaking == state /= "TlsHandshaking"
NeverReaches_TlsRelay == state /= "TlsRelay"

====
