---- MODULE DispatchDecision_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Cgi", "FastCgi", "File", "ForwardProxy", "Inline", "InlineWithAction", "Offload", "ProxyIntercept", "Queued", "ReverseProxy", "StreamingResponse", "WsProxy"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Cgi", "FastCgi", "File", "ForwardProxy", "Inline", "InlineWithAction", "Offload", "ProxyIntercept", "Queued", "ReverseProxy", "StreamingResponse", "WsProxy"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Inline", "Inline">>,  \* crates/httpe/src/cq/dispatch.rs:2404:9: 2404:39
  <<"InlineWithAction", "Inline">>,  \* 2 locations
  <<"InlineWithAction", "InlineWithAction">>  \* crates/httpe/src/cq/dispatch.rs:2408:9: 2408:57
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   cq::dispatch::dispatch_request at crates/httpe/src/cq/dispatch.rs:2404:9: 2404:39
Transition_Inline_To_Inline ==
  /\ state = "Inline"
  /\ state' = "Inline"

\* Extracted from:
\*   cq::protocol::<impl cq::handler::HttpConnectionHandler>::process_h2_plaintext at crates/httpe/src/cq/protocol.rs:2496:22: 2496:52
\*   cq::protocol::<impl cq::handler::HttpConnectionHandler>::process_quic_events at crates/httpe/src/cq/protocol.rs:3506:22: 3506:52
Transition_InlineWithAction_To_Inline ==
  /\ state = "InlineWithAction"
  /\ state' = "Inline"

\* Extracted from:
\*   cq::dispatch::dispatch_request at crates/httpe/src/cq/dispatch.rs:2408:9: 2408:57
Transition_InlineWithAction_To_InlineWithAction ==
  /\ state = "InlineWithAction"
  /\ state' = "InlineWithAction"

Next ==
  \/ Transition_Inline_To_Inline
  \/ Transition_InlineWithAction_To_Inline
  \/ Transition_InlineWithAction_To_InlineWithAction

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
NeverReaches_Cgi == state /= "Cgi"
NeverReaches_FastCgi == state /= "FastCgi"
NeverReaches_File == state /= "File"
NeverReaches_ForwardProxy == state /= "ForwardProxy"
NeverReaches_Inline == state /= "Inline"
NeverReaches_InlineWithAction == state /= "InlineWithAction"
NeverReaches_Offload == state /= "Offload"
NeverReaches_ProxyIntercept == state /= "ProxyIntercept"
NeverReaches_Queued == state /= "Queued"
NeverReaches_ReverseProxy == state /= "ReverseProxy"
NeverReaches_StreamingResponse == state /= "StreamingResponse"
NeverReaches_WsProxy == state /= "WsProxy"

====
