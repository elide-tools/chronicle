---- MODULE MutationType_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"After", "Append", "Before", "Prepend", "Remove", "RemoveAttribute", "SetAttribute", "SetInnerContent", "TagName"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"After", "Append", "Before", "Prepend", "Remove", "RemoveAttribute", "SetAttribute", "SetInnerContent", "TagName"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"After", "After">>,  \* crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
  <<"Append", "Append">>,  \* crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
  <<"Before", "Before">>,  \* crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
  <<"Prepend", "Prepend">>,  \* crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
  <<"Remove", "Remove">>,  \* crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
  <<"RemoveAttribute", "RemoveAttribute">>,  \* crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
  <<"SetAttribute", "SetAttribute">>,  \* crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
  <<"SetInnerContent", "SetInnerContent">>,  \* crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
  <<"TagName", "TagName">>  \* crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <middleware::html_rewriter::MutationType as std::clone::Clone>::clone at crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
Transition_After_To_After ==
  /\ state = "After"
  /\ state' = "After"

\* Extracted from:
\*   <middleware::html_rewriter::MutationType as std::clone::Clone>::clone at crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
Transition_Append_To_Append ==
  /\ state = "Append"
  /\ state' = "Append"

\* Extracted from:
\*   <middleware::html_rewriter::MutationType as std::clone::Clone>::clone at crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
Transition_Before_To_Before ==
  /\ state = "Before"
  /\ state' = "Before"

\* Extracted from:
\*   <middleware::html_rewriter::MutationType as std::clone::Clone>::clone at crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
Transition_Prepend_To_Prepend ==
  /\ state = "Prepend"
  /\ state' = "Prepend"

\* Extracted from:
\*   <middleware::html_rewriter::MutationType as std::clone::Clone>::clone at crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
Transition_Remove_To_Remove ==
  /\ state = "Remove"
  /\ state' = "Remove"

\* Extracted from:
\*   <middleware::html_rewriter::MutationType as std::clone::Clone>::clone at crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
Transition_RemoveAttribute_To_RemoveAttribute ==
  /\ state = "RemoveAttribute"
  /\ state' = "RemoveAttribute"

\* Extracted from:
\*   <middleware::html_rewriter::MutationType as std::clone::Clone>::clone at crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
Transition_SetAttribute_To_SetAttribute ==
  /\ state = "SetAttribute"
  /\ state' = "SetAttribute"

\* Extracted from:
\*   <middleware::html_rewriter::MutationType as std::clone::Clone>::clone at crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
Transition_SetInnerContent_To_SetInnerContent ==
  /\ state = "SetInnerContent"
  /\ state' = "SetInnerContent"

\* Extracted from:
\*   <middleware::html_rewriter::MutationType as std::clone::Clone>::clone at crates/httpe/src/middleware/html_rewriter.rs:317:10: 317:15
Transition_TagName_To_TagName ==
  /\ state = "TagName"
  /\ state' = "TagName"

Next ==
  \/ Transition_After_To_After
  \/ Transition_Append_To_Append
  \/ Transition_Before_To_Before
  \/ Transition_Prepend_To_Prepend
  \/ Transition_Remove_To_Remove
  \/ Transition_RemoveAttribute_To_RemoveAttribute
  \/ Transition_SetAttribute_To_SetAttribute
  \/ Transition_SetInnerContent_To_SetInnerContent
  \/ Transition_TagName_To_TagName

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
NeverReaches_After == state /= "After"
NeverReaches_Append == state /= "Append"
NeverReaches_Before == state /= "Before"
NeverReaches_Prepend == state /= "Prepend"
NeverReaches_Remove == state /= "Remove"
NeverReaches_RemoveAttribute == state /= "RemoveAttribute"
NeverReaches_SetAttribute == state /= "SetAttribute"
NeverReaches_SetInnerContent == state /= "SetInnerContent"
NeverReaches_TagName == state /= "TagName"

====
