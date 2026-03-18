---- MODULE CompiledHandler_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Admin", "Cgi", "FastCgi", "JsWorker", "Redirect", "Respond", "ReverseProxy", "StaticFiles"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Admin", "Cgi", "FastCgi", "JsWorker", "Redirect", "Respond", "ReverseProxy", "StaticFiles"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Admin", "Admin">>,  \* crates/httpe/src/routing/routes.rs:149:10: 149:15
  <<"Cgi", "Cgi">>,  \* crates/httpe/src/routing/routes.rs:149:10: 149:15
  <<"FastCgi", "FastCgi">>,  \* crates/httpe/src/routing/routes.rs:149:10: 149:15
  <<"JsWorker", "JsWorker">>,  \* crates/httpe/src/routing/routes.rs:149:10: 149:15
  <<"Redirect", "Redirect">>,  \* crates/httpe/src/routing/routes.rs:149:10: 149:15
  <<"Respond", "Respond">>,  \* crates/httpe/src/routing/routes.rs:149:10: 149:15
  <<"ReverseProxy", "ReverseProxy">>,  \* crates/httpe/src/routing/routes.rs:149:10: 149:15
  <<"StaticFiles", "StaticFiles">>  \* crates/httpe/src/routing/routes.rs:149:10: 149:15
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <routing::routes::CompiledHandler as std::clone::Clone>::clone at crates/httpe/src/routing/routes.rs:149:10: 149:15
Transition_Admin_To_Admin ==
  /\ state = "Admin"
  /\ state' = "Admin"

\* Extracted from:
\*   <routing::routes::CompiledHandler as std::clone::Clone>::clone at crates/httpe/src/routing/routes.rs:149:10: 149:15
Transition_Cgi_To_Cgi ==
  /\ state = "Cgi"
  /\ state' = "Cgi"

\* Extracted from:
\*   <routing::routes::CompiledHandler as std::clone::Clone>::clone at crates/httpe/src/routing/routes.rs:149:10: 149:15
Transition_FastCgi_To_FastCgi ==
  /\ state = "FastCgi"
  /\ state' = "FastCgi"

\* Extracted from:
\*   <routing::routes::CompiledHandler as std::clone::Clone>::clone at crates/httpe/src/routing/routes.rs:149:10: 149:15
Transition_JsWorker_To_JsWorker ==
  /\ state = "JsWorker"
  /\ state' = "JsWorker"

\* Extracted from:
\*   <routing::routes::CompiledHandler as std::clone::Clone>::clone at crates/httpe/src/routing/routes.rs:149:10: 149:15
Transition_Redirect_To_Redirect ==
  /\ state = "Redirect"
  /\ state' = "Redirect"

\* Extracted from:
\*   <routing::routes::CompiledHandler as std::clone::Clone>::clone at crates/httpe/src/routing/routes.rs:149:10: 149:15
Transition_Respond_To_Respond ==
  /\ state = "Respond"
  /\ state' = "Respond"

\* Extracted from:
\*   <routing::routes::CompiledHandler as std::clone::Clone>::clone at crates/httpe/src/routing/routes.rs:149:10: 149:15
Transition_ReverseProxy_To_ReverseProxy ==
  /\ state = "ReverseProxy"
  /\ state' = "ReverseProxy"

\* Extracted from:
\*   <routing::routes::CompiledHandler as std::clone::Clone>::clone at crates/httpe/src/routing/routes.rs:149:10: 149:15
Transition_StaticFiles_To_StaticFiles ==
  /\ state = "StaticFiles"
  /\ state' = "StaticFiles"

Next ==
  \/ Transition_Admin_To_Admin
  \/ Transition_Cgi_To_Cgi
  \/ Transition_FastCgi_To_FastCgi
  \/ Transition_JsWorker_To_JsWorker
  \/ Transition_Redirect_To_Redirect
  \/ Transition_Respond_To_Respond
  \/ Transition_ReverseProxy_To_ReverseProxy
  \/ Transition_StaticFiles_To_StaticFiles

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
NeverReaches_Admin == state /= "Admin"
NeverReaches_Cgi == state /= "Cgi"
NeverReaches_FastCgi == state /= "FastCgi"
NeverReaches_JsWorker == state /= "JsWorker"
NeverReaches_Redirect == state /= "Redirect"
NeverReaches_Respond == state /= "Respond"
NeverReaches_ReverseProxy == state /= "ReverseProxy"
NeverReaches_StaticFiles == state /= "StaticFiles"

====
