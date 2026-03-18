---- MODULE LogVariable_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Args", "BodyBytesSent", "Connection", "Host", "HttpHeader", "RemoteAddr", "RemotePort", "Request", "RequestId", "RequestLength", "RequestTime", "Scheme", "SentHttpHeader", "ServerProtocol", "SslCipher", "SslProtocol", "Status", "TimeIso8601", "TimeLocal", "UpstreamAddr", "UpstreamResponseTime", "UpstreamStatus", "Uri"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Args", "BodyBytesSent", "Connection", "Host", "HttpHeader", "RemoteAddr", "RemotePort", "Request", "RequestId", "RequestLength", "RequestTime", "Scheme", "SentHttpHeader", "ServerProtocol", "SslCipher", "SslProtocol", "Status", "TimeIso8601", "TimeLocal", "UpstreamAddr", "UpstreamResponseTime", "UpstreamStatus", "Uri"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Args", "Args">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"BodyBytesSent", "BodyBytesSent">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"Connection", "Connection">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"Host", "Host">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"HttpHeader", "HttpHeader">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"RemoteAddr", "RemoteAddr">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"RemotePort", "RemotePort">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"Request", "Request">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"RequestId", "RequestId">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"RequestLength", "RequestLength">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"RequestTime", "RequestTime">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"Scheme", "Scheme">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"SentHttpHeader", "SentHttpHeader">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"ServerProtocol", "ServerProtocol">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"SslCipher", "SslCipher">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"SslProtocol", "SslProtocol">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"Status", "Status">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"TimeIso8601", "TimeIso8601">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"TimeLocal", "TimeLocal">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"UpstreamAddr", "UpstreamAddr">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"UpstreamResponseTime", "UpstreamResponseTime">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"UpstreamStatus", "UpstreamStatus">>,  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
  <<"Uri", "Uri">>  \* crates/httpe/src/server/access_log.rs:87:17: 87:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_Args_To_Args ==
  /\ state = "Args"
  /\ state' = "Args"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_BodyBytesSent_To_BodyBytesSent ==
  /\ state = "BodyBytesSent"
  /\ state' = "BodyBytesSent"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_Connection_To_Connection ==
  /\ state = "Connection"
  /\ state' = "Connection"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_Host_To_Host ==
  /\ state = "Host"
  /\ state' = "Host"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_HttpHeader_To_HttpHeader ==
  /\ state = "HttpHeader"
  /\ state' = "HttpHeader"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_RemoteAddr_To_RemoteAddr ==
  /\ state = "RemoteAddr"
  /\ state' = "RemoteAddr"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_RemotePort_To_RemotePort ==
  /\ state = "RemotePort"
  /\ state' = "RemotePort"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_Request_To_Request ==
  /\ state = "Request"
  /\ state' = "Request"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_RequestId_To_RequestId ==
  /\ state = "RequestId"
  /\ state' = "RequestId"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_RequestLength_To_RequestLength ==
  /\ state = "RequestLength"
  /\ state' = "RequestLength"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_RequestTime_To_RequestTime ==
  /\ state = "RequestTime"
  /\ state' = "RequestTime"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_Scheme_To_Scheme ==
  /\ state = "Scheme"
  /\ state' = "Scheme"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_SentHttpHeader_To_SentHttpHeader ==
  /\ state = "SentHttpHeader"
  /\ state' = "SentHttpHeader"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_ServerProtocol_To_ServerProtocol ==
  /\ state = "ServerProtocol"
  /\ state' = "ServerProtocol"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_SslCipher_To_SslCipher ==
  /\ state = "SslCipher"
  /\ state' = "SslCipher"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_SslProtocol_To_SslProtocol ==
  /\ state = "SslProtocol"
  /\ state' = "SslProtocol"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_Status_To_Status ==
  /\ state = "Status"
  /\ state' = "Status"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_TimeIso8601_To_TimeIso8601 ==
  /\ state = "TimeIso8601"
  /\ state' = "TimeIso8601"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_TimeLocal_To_TimeLocal ==
  /\ state = "TimeLocal"
  /\ state' = "TimeLocal"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_UpstreamAddr_To_UpstreamAddr ==
  /\ state = "UpstreamAddr"
  /\ state' = "UpstreamAddr"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_UpstreamResponseTime_To_UpstreamResponseTime ==
  /\ state = "UpstreamResponseTime"
  /\ state' = "UpstreamResponseTime"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_UpstreamStatus_To_UpstreamStatus ==
  /\ state = "UpstreamStatus"
  /\ state' = "UpstreamStatus"

\* Extracted from:
\*   <server::access_log::LogVariable as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:87:17: 87:22
Transition_Uri_To_Uri ==
  /\ state = "Uri"
  /\ state' = "Uri"

Next ==
  \/ Transition_Args_To_Args
  \/ Transition_BodyBytesSent_To_BodyBytesSent
  \/ Transition_Connection_To_Connection
  \/ Transition_Host_To_Host
  \/ Transition_HttpHeader_To_HttpHeader
  \/ Transition_RemoteAddr_To_RemoteAddr
  \/ Transition_RemotePort_To_RemotePort
  \/ Transition_Request_To_Request
  \/ Transition_RequestId_To_RequestId
  \/ Transition_RequestLength_To_RequestLength
  \/ Transition_RequestTime_To_RequestTime
  \/ Transition_Scheme_To_Scheme
  \/ Transition_SentHttpHeader_To_SentHttpHeader
  \/ Transition_ServerProtocol_To_ServerProtocol
  \/ Transition_SslCipher_To_SslCipher
  \/ Transition_SslProtocol_To_SslProtocol
  \/ Transition_Status_To_Status
  \/ Transition_TimeIso8601_To_TimeIso8601
  \/ Transition_TimeLocal_To_TimeLocal
  \/ Transition_UpstreamAddr_To_UpstreamAddr
  \/ Transition_UpstreamResponseTime_To_UpstreamResponseTime
  \/ Transition_UpstreamStatus_To_UpstreamStatus
  \/ Transition_Uri_To_Uri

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
NeverReaches_Args == state /= "Args"
NeverReaches_BodyBytesSent == state /= "BodyBytesSent"
NeverReaches_Connection == state /= "Connection"
NeverReaches_Host == state /= "Host"
NeverReaches_HttpHeader == state /= "HttpHeader"
NeverReaches_RemoteAddr == state /= "RemoteAddr"
NeverReaches_RemotePort == state /= "RemotePort"
NeverReaches_Request == state /= "Request"
NeverReaches_RequestId == state /= "RequestId"
NeverReaches_RequestLength == state /= "RequestLength"
NeverReaches_RequestTime == state /= "RequestTime"
NeverReaches_Scheme == state /= "Scheme"
NeverReaches_SentHttpHeader == state /= "SentHttpHeader"
NeverReaches_ServerProtocol == state /= "ServerProtocol"
NeverReaches_SslCipher == state /= "SslCipher"
NeverReaches_SslProtocol == state /= "SslProtocol"
NeverReaches_Status == state /= "Status"
NeverReaches_TimeIso8601 == state /= "TimeIso8601"
NeverReaches_TimeLocal == state /= "TimeLocal"
NeverReaches_UpstreamAddr == state /= "UpstreamAddr"
NeverReaches_UpstreamResponseTime == state /= "UpstreamResponseTime"
NeverReaches_UpstreamStatus == state /= "UpstreamStatus"
NeverReaches_Uri == state /= "Uri"

====
