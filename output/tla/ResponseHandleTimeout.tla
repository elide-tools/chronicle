---- MODULE ResponseHandleTimeout ----
\* Behavioral TLA+ specification: JsResponseHandle timeout watchdog race.
\*
\* Models the concurrent interaction between a JS handler thread and a
\* timeout watchdog thread sharing an Arc<AtomicBool> (`timed_out`).
\*
\* Source:
\*   Handler: crates/httpe/src/cq/js_dispatch.rs:826-1144
\*   Watchdog: crates/httpe/src/cq/server.rs:362-403
\*
\* The handler uses a check-then-act pattern:
\*   1. is_timed_out() -> load(Acquire) returns false
\*   2. encoder.complete() sends response via channel
\*   3. cancel_watchdog() -> store(true, Release)
\*
\* The watchdog uses compare_exchange(false, true, AcqRel, Acquire):
\*   - If CAS succeeds (was false): send 504 Gateway Timeout
\*   - If CAS fails (was true): handler already responded, no-op
\*
\* KEY FINDING: The handler's check-then-act (load; send; store) is NOT
\* atomic. Between the load returning false (step 1) and the store setting
\* true (step 3), the watchdog's CAS can succeed and also send a response.
\* This produces a double-response: handler sends its response AND watchdog
\* sends 504. The same race exists in the Drop path despite cancel_watchdog()
\* being called before the send, because the check (is_timed_out) and the
\* store (cancel_watchdog) are still two separate operations.
\*
\* The Drop path in the actual code tries to mitigate by calling
\* cancel_watchdog() BEFORE sending, but this does not help because:
\*   1. is_timed_out() loads false   -- line 1111
\*   2. [WINDOW: watchdog CAS succeeds, sends 504]
\*   3. cancel_watchdog() stores true -- line 1118 (no-op, already true)
\*   4. encoder.error() sends 500    -- line 1122-1126 (DOUBLE RESPONSE)
\*
\* FIX: The handler should use compare_exchange(false, true) instead of
\* separate load() + store(). Only proceed to send if its own CAS succeeds.
\* This makes the handler and watchdog mutually exclusive.

EXTENDS Naturals, FiniteSets, TLC

\* -----------------------------------------------------------------------
\* Constants
\* -----------------------------------------------------------------------

CONSTANTS
  \* Which handler action to model.
  \* "complete" = one-shot response (check -> send -> cancel_watchdog)
  \* "drop"     = drop path (check -> cancel_watchdog -> send)
  MODE

\* -----------------------------------------------------------------------
\* Variables
\* -----------------------------------------------------------------------

VARIABLES
  state,                  \* ResponseHandleState: "Fresh", "Streaming", "Finalized"
  timed_out,              \* BOOLEAN — the shared Arc<AtomicBool>
  handler_pc,             \* handler thread program counter
  watchdog_pc,            \* watchdog thread program counter
  handler_saw_timeout,    \* handler's cached load of timed_out
  response_sent,          \* number of responses sent by the handler
  watchdog_response_sent  \* number of responses sent by the watchdog

vars == <<state, timed_out, handler_pc, watchdog_pc,
          handler_saw_timeout, response_sent, watchdog_response_sent>>

\* -----------------------------------------------------------------------
\* Type invariant
\* -----------------------------------------------------------------------

TypeOK ==
  /\ state \in {"Fresh", "Streaming", "Finalized"}
  /\ timed_out \in BOOLEAN
  /\ handler_pc \in {"ready", "checked", "sent", "cancelled", "done"}
  /\ watchdog_pc \in {"waiting", "cas", "send_504", "done"}
  /\ handler_saw_timeout \in BOOLEAN
  /\ response_sent \in 0..2
  /\ watchdog_response_sent \in 0..2

\* -----------------------------------------------------------------------
\* Initial state
\* -----------------------------------------------------------------------

Init ==
  /\ state = "Fresh"
  /\ timed_out = FALSE
  /\ handler_pc = "ready"
  /\ watchdog_pc = "waiting"
  /\ handler_saw_timeout = FALSE
  /\ response_sent = 0
  /\ watchdog_response_sent = 0

\* -----------------------------------------------------------------------
\* Handler actions
\*
\* Models the "complete" path (js_dispatch.rs:914-931):
\*   1. "ready" -> "checked":  is_timed_out() — Acquire load
\*   2. "checked" -> "sent":   encoder.complete() — sends response
\*   3. "sent" -> "cancelled": cancel_watchdog() — Release store(true)
\*   4. "cancelled" -> "done": state = Finalized
\*
\* Or the "drop" path (js_dispatch.rs:1109-1143):
\*   1. "ready" -> "checked":    is_timed_out() — Acquire load
\*   2. "checked" -> "cancelled": cancel_watchdog() — Release store(true)
\*   3. "cancelled" -> "sent":   encoder.error(500) — sends response
\*   4. "sent" -> "done":        done
\*
\* If is_timed_out() returns true, handler skips sending entirely.
\* -----------------------------------------------------------------------

\* Step 1: Handler loads timed_out flag (Acquire).
HandlerCheckTimeout ==
  /\ handler_pc = "ready"
  /\ handler_saw_timeout' = timed_out
  /\ handler_pc' = "checked"
  /\ UNCHANGED <<state, timed_out, watchdog_pc, response_sent, watchdog_response_sent>>

\* Step 2a (complete mode): If timed_out was false, send response.
HandlerSendResponse_Complete ==
  /\ MODE = "complete"
  /\ handler_pc = "checked"
  /\ handler_saw_timeout = FALSE
  /\ response_sent' = response_sent + 1
  /\ handler_pc' = "sent"
  /\ UNCHANGED <<state, timed_out, watchdog_pc, handler_saw_timeout, watchdog_response_sent>>

\* Step 3a (complete mode): After sending, cancel watchdog (store true).
HandlerCancelWatchdog_Complete ==
  /\ MODE = "complete"
  /\ handler_pc = "sent"
  /\ timed_out' = TRUE
  /\ handler_pc' = "cancelled"
  /\ state' = "Finalized"
  /\ UNCHANGED <<watchdog_pc, handler_saw_timeout, response_sent, watchdog_response_sent>>

\* Step 4a (complete mode): Done.
HandlerDone_Complete ==
  /\ MODE = "complete"
  /\ handler_pc = "cancelled"
  /\ handler_pc' = "done"
  /\ UNCHANGED <<state, timed_out, watchdog_pc, handler_saw_timeout,
                  response_sent, watchdog_response_sent>>

\* Step 2b (drop mode): If timed_out was false, cancel watchdog first.
HandlerCancelWatchdog_Drop ==
  /\ MODE = "drop"
  /\ handler_pc = "checked"
  /\ handler_saw_timeout = FALSE
  /\ timed_out' = TRUE
  /\ handler_pc' = "cancelled"
  /\ UNCHANGED <<state, watchdog_pc, handler_saw_timeout, response_sent, watchdog_response_sent>>

\* Step 3b (drop mode): Then send the fallback response (500 or BodyEnd).
HandlerSendResponse_Drop ==
  /\ MODE = "drop"
  /\ handler_pc = "cancelled"
  /\ response_sent' = response_sent + 1
  /\ handler_pc' = "sent"
  /\ state' = "Finalized"
  /\ UNCHANGED <<timed_out, watchdog_pc, handler_saw_timeout, watchdog_response_sent>>

\* Step 4b (drop mode): Done.
HandlerDone_Drop ==
  /\ MODE = "drop"
  /\ handler_pc = "sent"
  /\ handler_pc' = "done"
  /\ UNCHANGED <<state, timed_out, watchdog_pc, handler_saw_timeout,
                  response_sent, watchdog_response_sent>>

\* Handler early exit: timed_out was true, skip everything.
HandlerEarlyExit ==
  /\ handler_pc = "checked"
  /\ handler_saw_timeout = TRUE
  /\ state' = "Finalized"
  /\ handler_pc' = "done"
  /\ UNCHANGED <<timed_out, watchdog_pc, handler_saw_timeout,
                  response_sent, watchdog_response_sent>>

\* -----------------------------------------------------------------------
\* Watchdog actions
\*
\* Source: crates/httpe/src/cq/server.rs:382-401
\*   1. "waiting" -> "cas":     sleep expires (abstracted away)
\*   2. "cas" -> "send_504":    compare_exchange(false, true, AcqRel, Acquire) succeeds
\*   2. "cas" -> "done":        CAS fails (timed_out was already true)
\*   3. "send_504" -> "done":   send 504 via encoder
\* -----------------------------------------------------------------------

\* Watchdog timer fires, enters CAS attempt.
WatchdogFire ==
  /\ watchdog_pc = "waiting"
  /\ watchdog_pc' = "cas"
  /\ UNCHANGED <<state, timed_out, handler_pc, handler_saw_timeout,
                  response_sent, watchdog_response_sent>>

\* Watchdog CAS succeeds: timed_out was false, set to true.
WatchdogCasSuccess ==
  /\ watchdog_pc = "cas"
  /\ timed_out = FALSE
  /\ timed_out' = TRUE
  /\ watchdog_pc' = "send_504"
  /\ UNCHANGED <<state, handler_pc, handler_saw_timeout,
                  response_sent, watchdog_response_sent>>

\* Watchdog CAS fails: timed_out was already true, handler won.
WatchdogCasFail ==
  /\ watchdog_pc = "cas"
  /\ timed_out = TRUE
  /\ watchdog_pc' = "done"
  /\ UNCHANGED <<state, timed_out, handler_pc, handler_saw_timeout,
                  response_sent, watchdog_response_sent>>

\* Watchdog sends 504 response.
WatchdogSend504 ==
  /\ watchdog_pc = "send_504"
  /\ watchdog_response_sent' = watchdog_response_sent + 1
  /\ watchdog_pc' = "done"
  /\ UNCHANGED <<state, timed_out, handler_pc, handler_saw_timeout, response_sent>>

\* -----------------------------------------------------------------------
\* Terminal stutter: both threads done.
\* -----------------------------------------------------------------------

Stutter ==
  /\ handler_pc = "done"
  /\ watchdog_pc = "done"
  /\ UNCHANGED vars

\* -----------------------------------------------------------------------
\* Next-state relation
\* -----------------------------------------------------------------------

HandlerAction ==
  \/ HandlerCheckTimeout
  \/ HandlerSendResponse_Complete
  \/ HandlerCancelWatchdog_Complete
  \/ HandlerDone_Complete
  \/ HandlerCancelWatchdog_Drop
  \/ HandlerSendResponse_Drop
  \/ HandlerDone_Drop
  \/ HandlerEarlyExit

WatchdogAction ==
  \/ WatchdogFire
  \/ WatchdogCasSuccess
  \/ WatchdogCasFail
  \/ WatchdogSend504

Next ==
  \/ HandlerAction
  \/ WatchdogAction
  \/ Stutter

\* -----------------------------------------------------------------------
\* Fairness (needed for liveness properties)
\* -----------------------------------------------------------------------

Fairness ==
  /\ WF_vars(HandlerCheckTimeout)
  /\ WF_vars(HandlerSendResponse_Complete)
  /\ WF_vars(HandlerCancelWatchdog_Complete)
  /\ WF_vars(HandlerDone_Complete)
  /\ WF_vars(HandlerCancelWatchdog_Drop)
  /\ WF_vars(HandlerSendResponse_Drop)
  /\ WF_vars(HandlerDone_Drop)
  /\ WF_vars(HandlerEarlyExit)
  /\ WF_vars(WatchdogFire)
  /\ WF_vars(WatchdogCasSuccess)
  /\ WF_vars(WatchdogCasFail)
  /\ WF_vars(WatchdogSend504)

Spec == Init /\ [][Next]_vars /\ Fairness

\* -----------------------------------------------------------------------
\* Safety properties
\* -----------------------------------------------------------------------

\* Total number of responses sent by both threads.
TotalResponses == response_sent + watchdog_response_sent

\* INVARIANT: At most one response should be sent.
\* EXPECTED TO FAIL in "complete" mode (handler sends, then watchdog sends).
\* EXPECTED TO FAIL in "drop" mode (same race, smaller window).
NoDoubleResponse ==
  TotalResponses <= 1

\* INVARIANT: Both threads done implies at least one response was sent.
NoZeroResponse ==
  (handler_pc = "done" /\ watchdog_pc = "done") => TotalResponses >= 1

\* INVARIANT: If watchdog's CAS succeeded (it sent or will send 504),
\* handler should not have sent a response.
\* EXPECTED TO FAIL: handler can send between its check and cancel.
TimeoutPreventsHandlerResponse ==
  watchdog_response_sent > 0 => response_sent = 0

\* INVARIANT: If handler sent a response, watchdog should not send.
\* EXPECTED TO FAIL: watchdog CAS can succeed after handler's check
\* but before handler's cancel_watchdog().
CancelPreventsWatchdogResponse ==
  response_sent > 0 => watchdog_response_sent = 0

\* INVARIANT: In any terminal state, exactly one response was sent.
\* This is the key correctness property. EXPECTED TO FAIL.
ExactlyOneResponse ==
  (handler_pc = "done" /\ watchdog_pc = "done") => TotalResponses = 1

\* -----------------------------------------------------------------------
\* Liveness properties
\* -----------------------------------------------------------------------

\* Both threads eventually terminate.
Termination == <>(handler_pc = "done" /\ watchdog_pc = "done")

\* Eventually a response is sent.
EventualResponse == <>(TotalResponses > 0)

====
