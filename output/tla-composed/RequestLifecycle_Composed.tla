---- MODULE RequestLifecycle_Composed ----
\* =======================================================================
\* Composed TLA+ specification: CQ HTTP Server Request Lifecycle
\* =======================================================================
\*
\* Models the COMPLETE end-to-end request processing pipeline:
\*
\*   Client --[accept]--> Reactor --[work_queue]--> Worker --[JS dispatch]-->
\*   Worker --[done_queue + Dekker notify]--> Reactor --[drain + send]--> Client
\*
\* With concurrent timeout watchdogs that can race with handler responses.
\*
\* SUBSYSTEMS COMPOSED:
\*
\*   1. Dekker wakeup protocol (transport/cq/handler.rs)
\*      - pending flag (AtomicBool, SeqCst swap/load)
\*      - might_block flag (AtomicBool, SeqCst store/load)
\*      - woken flag (eventfd/pipe abstraction)
\*      Producer: swap(pending,true) -> load(might_block) -> write eventfd if blocking
\*      Reactor: store(might_block,true) -> load(pending) -> abort or block
\*
\*   2. Bounded channels (crossbeam bounded)
\*      - work_queue: reactor -> workers (request dispatch)
\*      - done_queue: workers -> reactor (response return)
\*      Bounded at CHANNEL_CAP. Send blocks/fails if full.
\*
\*   3. JS dispatch (worker threads)
\*      Worker dequeues from work_queue, processes, enqueues to done_queue,
\*      notifies reactor via Dekker protocol.
\*
\*   4. Response handle timeout (watchdog per request)
\*      Handler: load(timed_out) -> if false: send response + store(timed_out,true)
\*      Watchdog: compare_exchange(timed_out, false, true) -> if ok: send 504
\*      BUG: handler uses load+store (not CAS), allowing double-response.
\*
\*   5. Reactor drain loop
\*      Drains done_queue (capped at DRAIN_CAP), sends each response,
\*      self-re-notifies if items remain.
\*
\* THE INTERESTING BUGS are in the INTERACTION:
\*   - Dekker livelock: abort-block path doesn't drain channels (BUG 1)
\*   - Double response: handler/watchdog race on timed_out flag (BUG 2)
\*   - Composition: can a request be lost between subsystem handoffs?
\*
\* This spec models BUG 2 (ResponseHandle) in composition context.
\* BUG 1 (Dekker livelock) is modeled as the FIXED version because
\* the livelock prevents any progress at all and would trivially
\* violate all liveness properties. The fix (drain on abort) is assumed.
\*
\* Source files:
\*   crates/httpe/src/cq/handler.rs     — HttpConnectionHandler
\*   crates/httpe/src/cq/server.rs      — worker pool, watchdog spawn
\*   crates/httpe/src/cq/js_dispatch.rs — JsResponseHandle
\*   crates/transport/src/cq/handler.rs — ChannelNotifier (Dekker)
\*   crates/transport/src/cq/queue_*.rs — CQ backends
\*
\* =======================================================================

EXTENDS Naturals, FiniteSets, Sequences, TLC

\* -----------------------------------------------------------------------
\* Constants
\* -----------------------------------------------------------------------

CONSTANTS
  MAX_REQUESTS,   \* Total number of requests the client will generate (e.g. 2)
  NUM_WORKERS,    \* Number of worker threads (e.g. 2)
  CHANNEL_CAP,    \* Bounded channel capacity for both queues (e.g. 2)
  DRAIN_CAP       \* Max responses reactor drains per cycle (e.g. 2)

\* Derived sets
Requests == 1..MAX_REQUESTS
Workers  == 1..NUM_WORKERS

\* -----------------------------------------------------------------------
\* Variables
\* -----------------------------------------------------------------------

VARIABLES
  \* --- Client state ---
  next_request,      \* Next request ID to generate (1..MAX_REQUESTS+1)

  \* --- Bounded channel: work_queue (reactor -> workers) ---
  work_queue,        \* Sequence of request IDs waiting for worker pickup

  \* --- Bounded channel: done_queue (workers -> reactor) ---
  done_queue,        \* Sequence of request IDs whose responses are ready

  \* --- Per-request lifecycle state ---
  \* Tracks each request through the pipeline.
  \* "init"       — not yet submitted
  \* "queued"     — in work_queue, waiting for worker
  \* "dispatched" — picked up by a worker, JS handler running
  \* "handled"    — handler finished, response in done_queue
  \* "timed_out"  — watchdog sent 504, response in done_queue
  \* "responded"  — reactor sent exactly one response to client
  \* "double_responded" — BUG: reactor sent two responses
  request_state,     \* [Requests -> state string]

  \* --- Per-request timeout flag (the shared AtomicBool) ---
  \* Models Arc<AtomicBool> shared between handler and watchdog.
  timed_out,         \* [Requests -> BOOLEAN]

  \* --- Per-request: handler's cached load of timed_out ---
  \* The handler loads timed_out BEFORE deciding to send.
  \* The gap between this load and the subsequent store is the race window.
  handler_saw_timeout, \* [Requests -> BOOLEAN]

  \* --- Per-request response count ---
  \* How many responses have been generated for this request.
  \* In a correct system this should be exactly 1 when done.
  \* The bug allows 2.
  response_count,    \* [Requests -> 0..2]

  \* --- Per-request: has the watchdog fired yet? ---
  watchdog_fired,    \* [Requests -> BOOLEAN]

  \* --- Worker state ---
  worker_pc,         \* [Workers -> {"idle", "processing", "check_timeout",
                     \*              "send_response", "cancel_watchdog",
                     \*              "enqueue_done", "notify"}]
  worker_request,    \* [Workers -> Requests \cup {0}]  (0 = no request)

  \* --- Reactor state ---
  \* The reactor interleaves: accepting new connections, entering the
  \* Dekker blocking protocol, draining the done_queue.
  reactor_pc,        \* {"idle", "accept", "dispatch",
                     \*  "set_might_block", "check_pending", "blocked",
                     \*  "abort_drain", "drain_start", "drain_loop",
                     \*  "send_response", "check_more"}

  \* --- Dekker protocol variables ---
  pending,           \* BOOLEAN — coalescing notification flag
  might_block,       \* BOOLEAN — reactor about to enter blocking wait
  woken,             \* BOOLEAN — eventfd/pipe has been written

  \* --- Drain state ---
  drain_count,       \* How many items drained in current cycle
  drain_request,     \* Request ID currently being sent by reactor (0 = none)

  \* --- Final output ---
  responses_sent     \* [Requests -> Nat] — responses actually delivered to client

vars == <<next_request, work_queue, done_queue, request_state,
          timed_out, handler_saw_timeout, response_count, watchdog_fired,
          worker_pc, worker_request,
          reactor_pc, pending, might_block, woken,
          drain_count, drain_request, responses_sent>>

\* -----------------------------------------------------------------------
\* Type invariant
\* -----------------------------------------------------------------------

TypeOK ==
  /\ next_request \in 1..(MAX_REQUESTS + 1)
  /\ work_queue \in Seq(Requests)
  /\ Len(work_queue) <= CHANNEL_CAP
  /\ done_queue \in Seq(Requests)
  /\ Len(done_queue) <= CHANNEL_CAP
  /\ request_state \in [Requests -> {"init", "queued", "dispatched",
                                      "handled", "timed_out",
                                      "responded", "double_responded"}]
  /\ timed_out \in [Requests -> BOOLEAN]
  /\ handler_saw_timeout \in [Requests -> BOOLEAN]
  /\ response_count \in [Requests -> 0..2]
  /\ watchdog_fired \in [Requests -> BOOLEAN]
  /\ worker_pc \in [Workers -> {"idle", "processing", "check_timeout",
                                 "send_response", "cancel_watchdog",
                                 "enqueue_done", "notify"}]
  /\ worker_request \in [Workers -> 0..MAX_REQUESTS]
  /\ reactor_pc \in {"idle", "accept", "dispatch",
                      "set_might_block", "check_pending", "blocked",
                      "abort_drain", "drain_start", "drain_loop",
                      "send_response", "check_more"}
  /\ pending \in BOOLEAN
  /\ might_block \in BOOLEAN
  /\ woken \in BOOLEAN
  /\ drain_count \in 0..DRAIN_CAP
  /\ drain_request \in 0..MAX_REQUESTS
  /\ responses_sent \in [Requests -> 0..2]

\* -----------------------------------------------------------------------
\* Initial state
\* -----------------------------------------------------------------------

Init ==
  /\ next_request = 1
  /\ work_queue = <<>>
  /\ done_queue = <<>>
  /\ request_state = [r \in Requests |-> "init"]
  /\ timed_out = [r \in Requests |-> FALSE]
  /\ handler_saw_timeout = [r \in Requests |-> FALSE]
  /\ response_count = [r \in Requests |-> 0]
  /\ watchdog_fired = [r \in Requests |-> FALSE]
  /\ worker_pc = [w \in Workers |-> "idle"]
  /\ worker_request = [w \in Workers |-> 0]
  /\ reactor_pc = "idle"
  /\ pending = FALSE
  /\ might_block = FALSE
  /\ woken = FALSE
  /\ drain_count = 0
  /\ drain_request = 0
  /\ responses_sent = [r \in Requests |-> 0]

\* =======================================================================
\* REACTOR ACTIONS
\* =======================================================================
\* The reactor cycles through:
\*   idle -> accept (if requests available) -> dispatch (enqueue to work_queue)
\*   idle -> set_might_block -> check_pending -> blocked | abort_drain
\*   idle -> drain_start (if done_queue non-empty or woken/pending)
\*   drain_loop -> send_response -> check_more -> (drain_loop | idle)
\*
\* The Dekker protocol is INLINED into the reactor's blocking path.
\* =======================================================================

\* --- Accept: reactor picks up next client request ---
\* The reactor accepts a new request from the client and prepares
\* to dispatch it to a worker via the work_queue.
ReactorAccept ==
  /\ reactor_pc = "idle"
  /\ next_request <= MAX_REQUESTS
  /\ Len(work_queue) < CHANNEL_CAP
  /\ reactor_pc' = "dispatch"
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_pc, worker_request,
                  pending, might_block, woken,
                  drain_count, drain_request, responses_sent>>

\* --- Dispatch: enqueue request to work_queue ---
\* After accepting, the reactor pushes the request onto work_queue.
\* The request transitions from "init" to "queued".
ReactorDispatch ==
  /\ reactor_pc = "dispatch"
  /\ LET r == next_request IN
       /\ request_state[r] = "init"
       /\ work_queue' = Append(work_queue, r)
       /\ request_state' = [request_state EXCEPT ![r] = "queued"]
       /\ next_request' = next_request + 1
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<done_queue, timed_out, handler_saw_timeout, response_count,
                  watchdog_fired, worker_pc, worker_request,
                  pending, might_block, woken,
                  drain_count, drain_request, responses_sent>>

\* --- Drain start: reactor begins draining done_queue ---
\* The reactor checks if there are completed responses to drain.
\* This can happen when:
\*   (a) The reactor is idle and done_queue is non-empty, or
\*   (b) The reactor was woken (eventfd fired) or pending is set.
ReactorDrainStart ==
  /\ reactor_pc = "idle"
  /\ Len(done_queue) > 0
  /\ reactor_pc' = "drain_loop"
  /\ drain_count' = 0
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_pc, worker_request,
                  pending, might_block, woken,
                  drain_request, responses_sent>>

\* --- Drain loop: dequeue one response from done_queue ---
\* Pops the head of done_queue, records which request is being sent.
ReactorDrainDequeue ==
  /\ reactor_pc = "drain_loop"
  /\ Len(done_queue) > 0
  /\ drain_count < DRAIN_CAP
  /\ LET r == Head(done_queue) IN
       /\ done_queue' = Tail(done_queue)
       /\ drain_request' = r
       /\ reactor_pc' = "send_response"
  /\ UNCHANGED <<next_request, work_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_pc, worker_request,
                  pending, might_block, woken,
                  drain_count, responses_sent>>

\* --- Send response: reactor writes response to client connection ---
\* This is where the response is actually sent to the client.
\* The response_count tracks how many times this request has had a
\* response generated (by handler and/or watchdog). The responses_sent
\* tracks how many the reactor has actually forwarded to the client.
\*
\* CRITICAL: The reactor sends EVERY response it finds in done_queue.
\* It has no way to know if a duplicate was already sent. The double-
\* response bug manifests here: the reactor faithfully sends both the
\* handler's response and the watchdog's 504.
ReactorSendResponse ==
  /\ reactor_pc = "send_response"
  /\ drain_request > 0
  /\ LET r == drain_request IN
       /\ responses_sent' = [responses_sent EXCEPT ![r] = @ + 1]
       /\ request_state' = [request_state EXCEPT ![r] =
            IF responses_sent[r] = 0 THEN "responded"
            ELSE "double_responded"]
       /\ drain_count' = drain_count + 1
  /\ reactor_pc' = "check_more"
  /\ drain_request' = 0
  /\ UNCHANGED <<next_request, work_queue, done_queue,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_pc, worker_request,
                  pending, might_block, woken>>

\* --- Check more: decide whether to continue draining or stop ---
\* After sending one response, check if we hit the drain cap
\* or if there are more items.
ReactorCheckMore ==
  /\ reactor_pc = "check_more"
  /\ IF drain_count < DRAIN_CAP /\ Len(done_queue) > 0
     THEN \* Continue draining
          /\ reactor_pc' = "drain_loop"
          /\ UNCHANGED pending
     ELSE \* Either hit cap or queue empty.
          \* If queue still has items, self-re-notify (set pending).
          /\ reactor_pc' = "idle"
          /\ IF Len(done_queue) > 0
             THEN pending' = TRUE
             ELSE UNCHANGED pending
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_pc, worker_request,
                  might_block, woken,
                  drain_count, drain_request, responses_sent>>

\* --- Drain loop: queue is empty or cap reached (empty case) ---
\* If we entered drain_loop but queue is now empty, go idle.
ReactorDrainEmpty ==
  /\ reactor_pc = "drain_loop"
  /\ Len(done_queue) = 0
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_pc, worker_request,
                  pending, might_block, woken,
                  drain_count, drain_request, responses_sent>>

\* --- Drain loop: cap reached ---
\* We hit the drain cap. Self-re-notify if items remain.
ReactorDrainCapped ==
  /\ reactor_pc = "drain_loop"
  /\ drain_count >= DRAIN_CAP
  /\ reactor_pc' = "idle"
  /\ IF Len(done_queue) > 0
     THEN pending' = TRUE
     ELSE UNCHANGED pending
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_pc, worker_request,
                  might_block, woken,
                  drain_count, drain_request, responses_sent>>

\* =======================================================================
\* DEKKER BLOCKING PROTOCOL (inlined in reactor)
\* =======================================================================
\* When the reactor has nothing to drain and no pending accepts,
\* it enters the Dekker protocol to safely block.
\*
\* Protocol:
\*   1. store(might_block, true, SeqCst)
\*   2. load(pending, SeqCst)
\*   3a. if pending: abort block, clear might_block, drain channels (FIXED)
\*   3b. if !pending: block until woken
\*   4. on wakeup: clear might_block, clear pending, drain
\* =======================================================================

\* --- Step 1: Set might_block ---
\* Reactor wants to block. First, advertise intent.
ReactorSetMightBlock ==
  /\ reactor_pc = "idle"
  /\ Len(done_queue) = 0      \* Nothing to drain
  /\ ~woken                    \* Not already woken
  /\ ~pending                  \* No pending notification
  /\ might_block' = TRUE
  /\ reactor_pc' = "check_pending"
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_pc, worker_request,
                  pending, woken,
                  drain_count, drain_request, responses_sent>>

\* --- Step 2a: Pending is true -> abort block ---
\* Reactor sees pending=true, aborts the block.
\* FIXED VERSION: clears pending and drains (goes to drain_start).
ReactorAbortBlock ==
  /\ reactor_pc = "check_pending"
  /\ pending = TRUE
  /\ might_block' = FALSE
  /\ pending' = FALSE
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_pc, worker_request,
                  woken,
                  drain_count, drain_request, responses_sent>>

\* --- Step 2b: Pending is false -> enter blocking wait ---
ReactorEnterBlock ==
  /\ reactor_pc = "check_pending"
  /\ pending = FALSE
  /\ reactor_pc' = "blocked"
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_pc, worker_request,
                  pending, might_block, woken,
                  drain_count, drain_request, responses_sent>>

\* --- Step 3: Reactor wakes up from block (eventfd/pipe read) ---
ReactorWakeup ==
  /\ reactor_pc = "blocked"
  /\ woken = TRUE
  /\ might_block' = FALSE
  /\ woken' = FALSE
  /\ pending' = FALSE
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_pc, worker_request,
                  drain_count, drain_request, responses_sent>>

\* --- Handle woken while idle (eventfd fired before blocking) ---
ReactorDispatchWoken ==
  /\ reactor_pc = "idle"
  /\ woken = TRUE
  /\ woken' = FALSE
  /\ pending' = FALSE
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_pc, worker_request,
                  might_block,
                  drain_count, drain_request, responses_sent>>

\* --- Connection arrival wakes blocked reactor ---
\* In the real system, the reactor blocks on io_uring_enter/epoll_wait
\* which also services the multishot accept. A new TCP connection is a
\* CQE that wakes the reactor. This models that: if the reactor is
\* blocked and there are pending requests from the client, a connection
\* arrival wakes it. This prevents the trivial livelock where the
\* reactor blocks forever before any client requests arrive.
ReactorConnectionArrival ==
  /\ reactor_pc = "blocked"
  /\ next_request <= MAX_REQUESTS
  /\ might_block' = FALSE
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_pc, worker_request,
                  pending, woken,
                  drain_count, drain_request, responses_sent>>

\* =======================================================================
\* WORKER ACTIONS
\* =======================================================================
\* Each worker cycles:
\*   idle -> (dequeue from work_queue) -> processing -> check_timeout ->
\*   send_response -> cancel_watchdog -> enqueue_done -> notify -> idle
\*
\* The worker's "send_response" and "cancel_watchdog" model the buggy
\* check-then-act pattern from js_dispatch.rs:
\*   1. check_timeout:   load(timed_out, Acquire) -- cache result
\*   2. send_response:   if cached=false, enqueue response (response_count++)
\*   3. cancel_watchdog:  store(timed_out, true, Release)
\*
\* The gap between steps 1 and 3 is the race window.
\* =======================================================================

\* --- Worker dequeues a request from work_queue ---
WorkerDequeue(w) ==
  /\ worker_pc[w] = "idle"
  /\ Len(work_queue) > 0
  /\ LET r == Head(work_queue) IN
       /\ work_queue' = Tail(work_queue)
       /\ worker_request' = [worker_request EXCEPT ![w] = r]
       /\ request_state' = [request_state EXCEPT ![r] = "dispatched"]
       /\ worker_pc' = [worker_pc EXCEPT ![w] = "processing"]
  /\ UNCHANGED <<next_request, done_queue,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  reactor_pc, pending, might_block, woken,
                  drain_count, drain_request, responses_sent>>

\* --- Worker finishes JS processing, checks timeout ---
\* This is step 1: load(timed_out, Acquire).
\* The handler caches the result for the subsequent decision.
WorkerCheckTimeout(w) ==
  /\ worker_pc[w] = "processing"
  /\ LET r == worker_request[w] IN
       /\ handler_saw_timeout' = [handler_saw_timeout EXCEPT ![r] = timed_out[r]]
       /\ worker_pc' = [worker_pc EXCEPT ![w] = "check_timeout"]
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, response_count, watchdog_fired,
                  worker_request, reactor_pc, pending, might_block, woken,
                  drain_count, drain_request, responses_sent>>

\* --- Worker saw timeout=true: skip sending, go to cancel ---
\* Handler's early exit: timed_out was already set by watchdog.
WorkerTimeoutEarlyExit(w) ==
  /\ worker_pc[w] = "check_timeout"
  /\ LET r == worker_request[w] IN
       /\ handler_saw_timeout[r] = TRUE
       /\ worker_pc' = [worker_pc EXCEPT ![w] = "cancel_watchdog"]
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_request, reactor_pc, pending, might_block, woken,
                  drain_count, drain_request, responses_sent>>

\* --- Worker saw timeout=false: generate handler response ---
\* This is step 2: the handler sends its response.
\* It increments response_count (the response is generated) and
\* enqueues to done_queue.
\*
\* RACE WINDOW: Between WorkerCheckTimeout (load) and
\* WorkerCancelWatchdog (store), the watchdog can fire and also
\* generate a response.
WorkerSendResponse(w) ==
  /\ worker_pc[w] = "check_timeout"
  /\ LET r == worker_request[w] IN
       /\ handler_saw_timeout[r] = FALSE
       /\ response_count' = [response_count EXCEPT ![r] = @ + 1]
       /\ worker_pc' = [worker_pc EXCEPT ![w] = "send_response"]
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, handler_saw_timeout, watchdog_fired,
                  worker_request, reactor_pc, pending, might_block, woken,
                  drain_count, drain_request, responses_sent>>

\* --- Worker enqueues handler response to done_queue ---
WorkerEnqueueHandlerResponse(w) ==
  /\ worker_pc[w] = "send_response"
  /\ Len(done_queue) < CHANNEL_CAP
  /\ LET r == worker_request[w] IN
       /\ done_queue' = Append(done_queue, r)
       /\ worker_pc' = [worker_pc EXCEPT ![w] = "cancel_watchdog"]
  /\ UNCHANGED <<next_request, work_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  worker_request, reactor_pc, pending, might_block, woken,
                  drain_count, drain_request, responses_sent>>

\* --- Worker cancels watchdog: store(timed_out, true, Release) ---
\* This is step 3. If the watchdog already fired (CAS succeeded),
\* this store is a no-op (timed_out is already true).
WorkerCancelWatchdog(w) ==
  /\ worker_pc[w] = "cancel_watchdog"
  /\ LET r == worker_request[w] IN
       /\ timed_out' = [timed_out EXCEPT ![r] = TRUE]
       /\ worker_pc' = [worker_pc EXCEPT ![w] = "notify"]
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  handler_saw_timeout, response_count, watchdog_fired,
                  worker_request, reactor_pc, pending, might_block, woken,
                  drain_count, drain_request, responses_sent>>

\* --- Worker notifies reactor via Dekker protocol ---
\* This is the producer side of the Dekker wakeup:
\*   swap(pending, true) -> load(might_block) -> if true: write eventfd
\*
\* Modeled as a single atomic step (compositional abstraction):
\* The Dekker protocol's internal steps are individually verified in
\* dekker_wakeup_Concurrent.tla. Here we use the proven-correct
\* composite behavior: set pending, and if might_block, set woken.
WorkerNotify(w) ==
  /\ worker_pc[w] = "notify"
  /\ pending' = TRUE
  /\ IF might_block
     THEN woken' = TRUE
     ELSE UNCHANGED woken
  /\ worker_pc' = [worker_pc EXCEPT ![w] = "idle"]
  /\ worker_request' = [worker_request EXCEPT ![w] = 0]
  /\ UNCHANGED <<next_request, work_queue, done_queue, request_state,
                  timed_out, handler_saw_timeout, response_count, watchdog_fired,
                  reactor_pc, might_block,
                  drain_count, drain_request, responses_sent>>

\* =======================================================================
\* WATCHDOG ACTIONS
\* =======================================================================
\* For each dispatched request, a watchdog can non-deterministically fire.
\* The watchdog uses compare_exchange(false, true) on timed_out[r].
\*
\* The watchdog is modeled as a single action (CAS + conditional send)
\* because the CAS is truly atomic. The interesting race is between
\* the watchdog's CAS and the handler's non-atomic check+store.
\*
\* A watchdog can fire at any time while the request is in "dispatched"
\* state (worker is processing it). It can also fire after the handler
\* has checked but before it has cancelled — this is the race window.
\* =======================================================================

\* --- Watchdog fires: CAS on timed_out[r] ---
\* Precondition: request is dispatched AND watchdog hasn't already fired.
\* The CAS is atomic: if timed_out[r]=false, set true and send 504.
\* If timed_out[r]=true, the handler already cancelled — no-op.
\* Watchdog CAS succeeds path: only fires when done_queue has space.
\* In the real system, the watchdog thread calls crossbeam::send()
\* which blocks until space is available. We model this by requiring
\* the queue to have room (the watchdog is "blocked" until it does).
WatchdogFire(r) ==
  /\ request_state[r] = "dispatched"
  /\ watchdog_fired[r] = FALSE
  /\ IF timed_out[r] = FALSE
     THEN \* CAS would succeed: need space in done_queue to enqueue 504
          /\ Len(done_queue) < CHANNEL_CAP
          /\ watchdog_fired' = [watchdog_fired EXCEPT ![r] = TRUE]
          /\ timed_out' = [timed_out EXCEPT ![r] = TRUE]
          /\ response_count' = [response_count EXCEPT ![r] = @ + 1]
          /\ done_queue' = Append(done_queue, r)
          \* Watchdog also notifies reactor (Dekker)
          /\ pending' = TRUE
          /\ IF might_block THEN woken' = TRUE ELSE UNCHANGED woken
     ELSE \* CAS fails: handler already cancelled, no-op
          /\ watchdog_fired' = [watchdog_fired EXCEPT ![r] = TRUE]
          /\ UNCHANGED <<timed_out, response_count, done_queue, pending, woken>>
  /\ UNCHANGED <<next_request, work_queue, request_state,
                  handler_saw_timeout,
                  worker_pc, worker_request,
                  reactor_pc, might_block,
                  drain_count, drain_request, responses_sent>>

\* =======================================================================
\* Next-state relation
\* =======================================================================

ReactorAction ==
  \/ ReactorAccept
  \/ ReactorDispatch
  \/ ReactorDrainStart
  \/ ReactorDrainDequeue
  \/ ReactorSendResponse
  \/ ReactorCheckMore
  \/ ReactorDrainEmpty
  \/ ReactorDrainCapped
  \/ ReactorSetMightBlock
  \/ ReactorAbortBlock
  \/ ReactorEnterBlock
  \/ ReactorWakeup
  \/ ReactorDispatchWoken
  \/ ReactorConnectionArrival

WorkerAction(w) ==
  \/ WorkerDequeue(w)
  \/ WorkerCheckTimeout(w)
  \/ WorkerTimeoutEarlyExit(w)
  \/ WorkerSendResponse(w)
  \/ WorkerEnqueueHandlerResponse(w)
  \/ WorkerCancelWatchdog(w)
  \/ WorkerNotify(w)

Next ==
  \/ ReactorAction
  \/ \E w \in Workers : WorkerAction(w)
  \/ \E r \in Requests : WatchdogFire(r)

\* =======================================================================
\* Fairness
\* =======================================================================
\* Weak fairness on all reactor and worker actions ensures progress.
\* The watchdog is NOT given fairness — it may or may not fire.
\* This models the real system: timeouts are non-deterministic.
\* The key property is: whether or not the watchdog fires,
\* every request gets exactly one response.
\*
\* We DO give WF to all worker steps so workers make progress.
\* We DO give WF to all reactor steps so reactor makes progress.
\* We do NOT give WF to WatchdogFire — it's a hazard, not an obligation.

Fairness ==
  \* Strong fairness on accept/connection: if the reactor repeatedly
  \* becomes idle while requests are available, it MUST eventually
  \* accept. In the real system this is guaranteed by the kernel
  \* delivering accept CQEs.
  /\ SF_vars(ReactorAccept)
  /\ WF_vars(ReactorDispatch)
  /\ WF_vars(ReactorDrainStart)
  /\ WF_vars(ReactorDrainDequeue)
  /\ WF_vars(ReactorSendResponse)
  /\ WF_vars(ReactorCheckMore)
  /\ WF_vars(ReactorDrainEmpty)
  /\ WF_vars(ReactorDrainCapped)
  /\ WF_vars(ReactorSetMightBlock)
  /\ WF_vars(ReactorAbortBlock)
  /\ WF_vars(ReactorEnterBlock)
  /\ WF_vars(ReactorWakeup)
  /\ WF_vars(ReactorDispatchWoken)
  /\ SF_vars(ReactorConnectionArrival)
  /\ \A w \in Workers :
       /\ WF_vars(WorkerDequeue(w))
       /\ WF_vars(WorkerCheckTimeout(w))
       /\ WF_vars(WorkerTimeoutEarlyExit(w))
       /\ WF_vars(WorkerSendResponse(w))
       /\ WF_vars(WorkerEnqueueHandlerResponse(w))
       /\ WF_vars(WorkerCancelWatchdog(w))
       /\ WF_vars(WorkerNotify(w))

Spec == Init /\ [][Next]_vars /\ Fairness

\* =======================================================================
\* SAFETY PROPERTIES
\* =======================================================================

\* --- S1: NoDuplicateResponse (expected to FAIL — this is the bug) ---
\* No request should have more than one response delivered to the client.
\* The ResponseHandle double-response bug violates this.
NoDuplicateResponse ==
  \A r \in Requests : responses_sent[r] <= 1

\* --- S2: NoDoubleGeneration (expected to FAIL) ---
\* No request should have more than one response generated.
\* This catches the race at the generation level (before reactor drain).
NoDoubleGeneration ==
  \A r \in Requests : response_count[r] <= 1

\* --- S3: NoLostRequest (safety part) ---
\* Once a request enters the pipeline (state != "init"), it must not
\* revert to "init". States are monotonically forward.
NoRequestRegression ==
  \A r \in Requests :
    request_state[r] # "init" => request_state'[r] # "init"

\* --- S4: ResponseImpliesRequest ---
\* A response can only be sent for a request that was dispatched.
ResponseImpliesRequest ==
  \A r \in Requests :
    responses_sent[r] > 0 => request_state[r] \in {"responded", "double_responded"}

\* --- S5: ChannelBounds ---
\* Both channels respect their capacity bounds at all times.
ChannelBounds ==
  /\ Len(work_queue) <= CHANNEL_CAP
  /\ Len(done_queue) <= CHANNEL_CAP

\* =======================================================================
\* LIVENESS PROPERTIES
\* =======================================================================

\* --- L1: Every request eventually gets at least one response ---
\* (This should hold even with the bug — the bug is about TOO MANY
\* responses, not zero responses.)
EventualResponse ==
  \A r \in Requests : <>(responses_sent[r] >= 1)

\* --- L2: Reactor always eventually returns to idle (while work exists) ---
\* Once all requests are responded, the reactor may permanently block.
\* This is correct terminal behavior. We only require progress while
\* there is outstanding work.
ReactorProgress ==
  []((\E r \in Requests : request_state[r] \notin {"responded", "double_responded"})
     => <>(reactor_pc = "idle"))

\* --- L3: All workers eventually return to idle ---
WorkerProgress == \A w \in Workers : []<>(worker_pc[w] = "idle")

\* --- L4: The system eventually processes all requests ---
\* All MAX_REQUESTS eventually reach a terminal state.
AllRequestsProcessed ==
  <>(\A r \in Requests :
       request_state[r] \in {"responded", "double_responded"})

\* =======================================================================
\* DERIVED PROPERTIES
\* =======================================================================

\* --- ExactlyOneResponse: the ideal correctness property ---
\* Every request gets exactly one response (no double, no zero).
\* Combines NoDuplicateResponse (safety) and EventualResponse (liveness).
\* EXPECTED TO FAIL: the double-response bug violates this.
ExactlyOneResponse ==
  \A r \in Requests :
    request_state[r] \in {"responded", "double_responded"}
      => responses_sent[r] = 1

\* --- Accounting: response_count matches responses_sent ---
\* Every generated response eventually gets sent.
\* (In steady state, not during drain.)
EventualAccounting ==
  <>(\A r \in Requests :
       response_count[r] = responses_sent[r])

====
