---- MODULE CompiledMatcher_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Always", "CookieExact", "CookieExists", "DayOfWeek", "HeaderContains", "HeaderExact", "HeaderExists", "HeaderRegex", "IsTls", "Method", "Never", "PathExact", "PathGlob", "PathPrefix", "PathRegex", "PathSuffix", "QueryParam", "QueryParamExists", "RequestSizeGt", "SrcIp", "SrcIpRange", "SslVersion", "StickTableGt", "TimeRange"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Always", "CookieExact", "CookieExists", "DayOfWeek", "HeaderContains", "HeaderExact", "HeaderExists", "HeaderRegex", "IsTls", "Method", "Never", "PathExact", "PathGlob", "PathPrefix", "PathRegex", "PathSuffix", "QueryParam", "QueryParamExists", "RequestSizeGt", "SrcIp", "SrcIpRange", "SslVersion", "StickTableGt", "TimeRange"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Always", "Always">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"CookieExact", "CookieExact">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"CookieExists", "CookieExists">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"DayOfWeek", "DayOfWeek">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"HeaderContains", "HeaderContains">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"HeaderExact", "HeaderExact">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"HeaderExists", "HeaderExists">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"HeaderRegex", "HeaderRegex">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"IsTls", "IsTls">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"Method", "Method">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"Never", "Never">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"PathExact", "PathExact">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"PathGlob", "PathGlob">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"PathPrefix", "PathPrefix">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"PathRegex", "PathRegex">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"PathSuffix", "PathSuffix">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"QueryParam", "QueryParam">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"QueryParamExists", "QueryParamExists">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"RequestSizeGt", "RequestSizeGt">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"SrcIp", "SrcIp">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"SrcIpRange", "SrcIpRange">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"SslVersion", "SslVersion">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"StickTableGt", "StickTableGt">>,  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
  <<"TimeRange", "TimeRange">>  \* crates/httpe/src/middleware/acl.rs:379:17: 379:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_Always_To_Always ==
  /\ state = "Always"
  /\ state' = "Always"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_CookieExact_To_CookieExact ==
  /\ state = "CookieExact"
  /\ state' = "CookieExact"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_CookieExists_To_CookieExists ==
  /\ state = "CookieExists"
  /\ state' = "CookieExists"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_DayOfWeek_To_DayOfWeek ==
  /\ state = "DayOfWeek"
  /\ state' = "DayOfWeek"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_HeaderContains_To_HeaderContains ==
  /\ state = "HeaderContains"
  /\ state' = "HeaderContains"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_HeaderExact_To_HeaderExact ==
  /\ state = "HeaderExact"
  /\ state' = "HeaderExact"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_HeaderExists_To_HeaderExists ==
  /\ state = "HeaderExists"
  /\ state' = "HeaderExists"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_HeaderRegex_To_HeaderRegex ==
  /\ state = "HeaderRegex"
  /\ state' = "HeaderRegex"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_IsTls_To_IsTls ==
  /\ state = "IsTls"
  /\ state' = "IsTls"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_Method_To_Method ==
  /\ state = "Method"
  /\ state' = "Method"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_Never_To_Never ==
  /\ state = "Never"
  /\ state' = "Never"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_PathExact_To_PathExact ==
  /\ state = "PathExact"
  /\ state' = "PathExact"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_PathGlob_To_PathGlob ==
  /\ state = "PathGlob"
  /\ state' = "PathGlob"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_PathPrefix_To_PathPrefix ==
  /\ state = "PathPrefix"
  /\ state' = "PathPrefix"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_PathRegex_To_PathRegex ==
  /\ state = "PathRegex"
  /\ state' = "PathRegex"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_PathSuffix_To_PathSuffix ==
  /\ state = "PathSuffix"
  /\ state' = "PathSuffix"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_QueryParam_To_QueryParam ==
  /\ state = "QueryParam"
  /\ state' = "QueryParam"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_QueryParamExists_To_QueryParamExists ==
  /\ state = "QueryParamExists"
  /\ state' = "QueryParamExists"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_RequestSizeGt_To_RequestSizeGt ==
  /\ state = "RequestSizeGt"
  /\ state' = "RequestSizeGt"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_SrcIp_To_SrcIp ==
  /\ state = "SrcIp"
  /\ state' = "SrcIp"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_SrcIpRange_To_SrcIpRange ==
  /\ state = "SrcIpRange"
  /\ state' = "SrcIpRange"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_SslVersion_To_SslVersion ==
  /\ state = "SslVersion"
  /\ state' = "SslVersion"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_StickTableGt_To_StickTableGt ==
  /\ state = "StickTableGt"
  /\ state' = "StickTableGt"

\* Extracted from:
\*   <middleware::acl::CompiledMatcher as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:379:17: 379:22
Transition_TimeRange_To_TimeRange ==
  /\ state = "TimeRange"
  /\ state' = "TimeRange"

Next ==
  \/ Transition_Always_To_Always
  \/ Transition_CookieExact_To_CookieExact
  \/ Transition_CookieExists_To_CookieExists
  \/ Transition_DayOfWeek_To_DayOfWeek
  \/ Transition_HeaderContains_To_HeaderContains
  \/ Transition_HeaderExact_To_HeaderExact
  \/ Transition_HeaderExists_To_HeaderExists
  \/ Transition_HeaderRegex_To_HeaderRegex
  \/ Transition_IsTls_To_IsTls
  \/ Transition_Method_To_Method
  \/ Transition_Never_To_Never
  \/ Transition_PathExact_To_PathExact
  \/ Transition_PathGlob_To_PathGlob
  \/ Transition_PathPrefix_To_PathPrefix
  \/ Transition_PathRegex_To_PathRegex
  \/ Transition_PathSuffix_To_PathSuffix
  \/ Transition_QueryParam_To_QueryParam
  \/ Transition_QueryParamExists_To_QueryParamExists
  \/ Transition_RequestSizeGt_To_RequestSizeGt
  \/ Transition_SrcIp_To_SrcIp
  \/ Transition_SrcIpRange_To_SrcIpRange
  \/ Transition_SslVersion_To_SslVersion
  \/ Transition_StickTableGt_To_StickTableGt
  \/ Transition_TimeRange_To_TimeRange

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
NeverReaches_Always == state /= "Always"
NeverReaches_CookieExact == state /= "CookieExact"
NeverReaches_CookieExists == state /= "CookieExists"
NeverReaches_DayOfWeek == state /= "DayOfWeek"
NeverReaches_HeaderContains == state /= "HeaderContains"
NeverReaches_HeaderExact == state /= "HeaderExact"
NeverReaches_HeaderExists == state /= "HeaderExists"
NeverReaches_HeaderRegex == state /= "HeaderRegex"
NeverReaches_IsTls == state /= "IsTls"
NeverReaches_Method == state /= "Method"
NeverReaches_Never == state /= "Never"
NeverReaches_PathExact == state /= "PathExact"
NeverReaches_PathGlob == state /= "PathGlob"
NeverReaches_PathPrefix == state /= "PathPrefix"
NeverReaches_PathRegex == state /= "PathRegex"
NeverReaches_PathSuffix == state /= "PathSuffix"
NeverReaches_QueryParam == state /= "QueryParam"
NeverReaches_QueryParamExists == state /= "QueryParamExists"
NeverReaches_RequestSizeGt == state /= "RequestSizeGt"
NeverReaches_SrcIp == state /= "SrcIp"
NeverReaches_SrcIpRange == state /= "SrcIpRange"
NeverReaches_SslVersion == state /= "SslVersion"
NeverReaches_StickTableGt == state /= "StickTableGt"
NeverReaches_TimeRange == state /= "TimeRange"

====
