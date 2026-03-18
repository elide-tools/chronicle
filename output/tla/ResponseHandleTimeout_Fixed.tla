---- MODULE ResponseHandleTimeout_Fixed ----
\* Behavioral TLA+ specification: JsResponseHandle timeout watchdog race — FIXED.
\*
\* This models the corrected protocol where the handler uses
\* compare_exchange(false, true) instead of separate load() + store().
\* Both the handler and watchdog compete with CAS on the same flag.
\* Only the thread whose CAS succeeds may send a response.
\*
\* FIX: Replace the handler's two-step check-then-cancel with a single
\* atomic compare_exchange. The handler's response methods should:
\*   1. CAS timed_out: false -> true (same as watchdog)
\*   2. If CAS succeeds: send response (handler "claimed" the slot)
\*   3. If CAS fails: watchdog already fired, become no-op
\*
\* This eliminates the window between check and cancel where the watchdog
\* can interleave.
\*
\* Source (proposed fix for):
\*   Handler: crates/httpe/src/cq/js_dispatch.rs:826-1144
\*   Watchdog: crates/httpe/src/cq/server.rs:362-403

EXTENDS Naturals, FiniteSets, TLC

\* -----------------------------------------------------------------------
\* Variables
\* -----------------------------------------------------------------------

VARIABLES
  state,                  \* ResponseHandleState
  timed_out,              \* BOOLEAN — the shared Arc<AtomicBool>
  handler_pc,             \* handler thread program counter
  watchdog_pc,            \* watchdog thread program counter
  handler_cas_won,        \* did handler's CAS succeed?
  response_sent,          \* number of responses sent by the handler
  watchdog_response_sent  \* number of responses sent by the watchdog

vars == <<state, timed_out, handler_pc, watchdog_pc,
          handler_cas_won, response_sent, watchdog_response_sent>>

\* -----------------------------------------------------------------------
\* Type invariant
\* -----------------------------------------------------------------------

TypeOK ==
  /\ state \in {"Fresh", "Streaming", "Finalized"}
  /\ timed_out \in BOOLEAN
  /\ handler_pc \in {"ready", "cas", "send", "done"}
  /\ watchdog_pc \in {"waiting", "cas", "send_504", "done"}
  /\ handler_cas_won \in BOOLEAN
  /\ response_sent \in 0..1
  /\ watchdog_response_sent \in 0..1

\* -----------------------------------------------------------------------
\* Initial state
\* -----------------------------------------------------------------------

Init ==
  /\ state = "Fresh"
  /\ timed_out = FALSE
  /\ handler_pc = "ready"
  /\ watchdog_pc = "waiting"
  /\ handler_cas_won = FALSE
  /\ response_sent = 0
  /\ watchdog_response_sent = 0

\* -----------------------------------------------------------------------
\* Handler actions (FIXED: uses CAS instead of load+store)
\*
\* Fixed protocol:
\*   1. compare_exchange(false, true, AcqRel, Acquire)
\*   2. If CAS succeeded: send response, set state = Finalized
\*   3. If CAS failed: watchdog won, set state = Finalized, no send
\* -----------------------------------------------------------------------

\* Handler begins response (enters CAS phase).
HandlerBegin ==
  /\ handler_pc = "ready"
  /\ handler_pc' = "cas"
  /\ UNCHANGED <<state, timed_out, watchdog_pc, handler_cas_won,
                  response_sent, watchdog_response_sent>>

\* Handler CAS succeeds: timed_out was false, set to true. Handler won.
HandlerCasSuccess ==
  /\ handler_pc = "cas"
  /\ timed_out = FALSE
  /\ timed_out' = TRUE
  /\ handler_cas_won' = TRUE
  /\ handler_pc' = "send"
  /\ UNCHANGED <<state, watchdog_pc, response_sent, watchdog_response_sent>>

\* Handler CAS fails: timed_out was already true (watchdog won).
HandlerCasFail ==
  /\ handler_pc = "cas"
  /\ timed_out = TRUE
  /\ handler_cas_won' = FALSE
  /\ handler_pc' = "done"
  /\ state' = "Finalized"
  /\ UNCHANGED <<timed_out, watchdog_pc, response_sent, watchdog_response_sent>>

\* Handler sends response (only reachable if CAS succeeded).
HandlerSend ==
  /\ handler_pc = "send"
  /\ handler_cas_won = TRUE
  /\ response_sent' = response_sent + 1
  /\ state' = "Finalized"
  /\ handler_pc' = "done"
  /\ UNCHANGED <<timed_out, watchdog_pc, handler_cas_won, watchdog_response_sent>>

\* -----------------------------------------------------------------------
\* Watchdog actions (unchanged from buggy version)
\* -----------------------------------------------------------------------

WatchdogFire ==
  /\ watchdog_pc = "waiting"
  /\ watchdog_pc' = "cas"
  /\ UNCHANGED <<state, timed_out, handler_pc, handler_cas_won,
                  response_sent, watchdog_response_sent>>

WatchdogCasSuccess ==
  /\ watchdog_pc = "cas"
  /\ timed_out = FALSE
  /\ timed_out' = TRUE
  /\ watchdog_pc' = "send_504"
  /\ UNCHANGED <<state, handler_pc, handler_cas_won,
                  response_sent, watchdog_response_sent>>

WatchdogCasFail ==
  /\ watchdog_pc = "cas"
  /\ timed_out = TRUE
  /\ watchdog_pc' = "done"
  /\ UNCHANGED <<state, timed_out, handler_pc, handler_cas_won,
                  response_sent, watchdog_response_sent>>

WatchdogSend504 ==
  /\ watchdog_pc = "send_504"
  /\ watchdog_response_sent' = watchdog_response_sent + 1
  /\ watchdog_pc' = "done"
  /\ UNCHANGED <<state, timed_out, handler_pc, handler_cas_won, response_sent>>

\* -----------------------------------------------------------------------
\* Stutter
\* -----------------------------------------------------------------------

Stutter ==
  /\ handler_pc = "done"
  /\ watchdog_pc = "done"
  /\ UNCHANGED vars

\* -----------------------------------------------------------------------
\* Next-state relation
\* -----------------------------------------------------------------------

Next ==
  \/ HandlerBegin
  \/ HandlerCasSuccess
  \/ HandlerCasFail
  \/ HandlerSend
  \/ WatchdogFire
  \/ WatchdogCasSuccess
  \/ WatchdogCasFail
  \/ WatchdogSend504
  \/ Stutter

\* -----------------------------------------------------------------------
\* Fairness
\* -----------------------------------------------------------------------

Fairness ==
  /\ WF_vars(HandlerBegin)
  /\ WF_vars(HandlerCasSuccess)
  /\ WF_vars(HandlerCasFail)
  /\ WF_vars(HandlerSend)
  /\ WF_vars(WatchdogFire)
  /\ WF_vars(WatchdogCasSuccess)
  /\ WF_vars(WatchdogCasFail)
  /\ WF_vars(WatchdogSend504)

Spec == Init /\ [][Next]_vars /\ Fairness

\* -----------------------------------------------------------------------
\* Safety properties — ALL should pass in the fixed version.
\* -----------------------------------------------------------------------

TotalResponses == response_sent + watchdog_response_sent

NoDoubleResponse ==
  TotalResponses <= 1

NoZeroResponse ==
  (handler_pc = "done" /\ watchdog_pc = "done") => TotalResponses >= 1

TimeoutPreventsHandlerResponse ==
  watchdog_response_sent > 0 => response_sent = 0

CancelPreventsWatchdogResponse ==
  response_sent > 0 => watchdog_response_sent = 0

ExactlyOneResponse ==
  (handler_pc = "done" /\ watchdog_pc = "done") => TotalResponses = 1

\* -----------------------------------------------------------------------
\* Liveness properties
\* -----------------------------------------------------------------------

Termination == <>(handler_pc = "done" /\ watchdog_pc = "done")

EventualResponse == <>(TotalResponses > 0)

====
