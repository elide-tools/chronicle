---- MODULE DekkerWakeupBehavioral ----
\* Hand-crafted behavioral TLA+ specification of the Dekker-style
\* wakeup protocol in whiplash's CQ (completion queue) event loop.
\*
\* FINDING: The original code has a livelock bug in the abort-block path.
\* When the reactor aborts blocking because it sees pending=TRUE, it does
\* NOT drain the channel or clear the pending flag. This means:
\*   1. Producer pushes data, sets pending=TRUE, sees might_block=FALSE
\*   2. Reactor sets might_block=TRUE, sees pending=TRUE, aborts block
\*   3. Reactor returns to idle. Pending is still TRUE. Data is undrained.
\*   4. Next producer push sees was_pending=TRUE, skips eventfd write
\*   5. Reactor clears pending (lost the new notification!)
\*   6. Reactor blocks — but no eventfd was written. LIVELOCK.
\*
\* FIX: In the abort-block path, the reactor must call on_channel_ready
\* (drain the channel) and clear_pending before returning to idle.
\*
\* This spec models the FIXED protocol. See DekkerWakeupBuggy.tla for
\* the original code that TLC proves has a livelock.
\*
\* Protocol (FIXED):
\*   Producer: channel.send(data) -> pending.swap(true, SeqCst)
\*             -> might_block.load(SeqCst)
\*             -> if (might_block AND !was_pending) write_eventfd
\*   Reactor:  [drain CQEs] -> might_block.store(true, SeqCst)
\*             -> pending.load(SeqCst)
\*             -> if pending: clear_pending, drain_channel, return
\*             -> else: block -> on eventfd: clear_pending, drain_channel
\*
\* Source:
\*   Producer: crates/transport/src/cq/handler.rs:609 (ChannelNotifier::notify)
\*   Reactor:  crates/transport/src/cq/queue_uring.rs:4524-4667 (poll_dispatch)
\*   Dispatch: crates/transport/src/cq/queue_uring.rs:4707-4725 (dispatch_cqe channel path)

EXTENDS Naturals, FiniteSets, TLC

CONSTANTS
  MAX_DATA,       \* max items in channel (small for model checking: 2)
  NUM_PRODUCERS   \* number of producer processes (2)

Producers == 1..NUM_PRODUCERS

\* -----------------------------------------------------------------------
\* Variables
\* -----------------------------------------------------------------------

VARIABLES
  pending,          \* BOOLEAN — coalescing flag (atomic, shared)
  might_block,      \* BOOLEAN — reactor's "about to block" flag (atomic, shared)
  data_in_channel,  \* Nat — items in the crossbeam channel
  woken,            \* BOOLEAN — eventfd has been written (unread)
  reactor_pc,       \* reactor program counter
  producer_pc,      \* function: producer id -> program counter
  was_pending,      \* function: producer id -> captured swap result
  saw_might_block   \* function: producer id -> captured load result

vars == <<pending, might_block, data_in_channel, woken,
          reactor_pc, producer_pc, was_pending, saw_might_block>>

\* -----------------------------------------------------------------------
\* Type invariant
\* -----------------------------------------------------------------------

TypeOK ==
  /\ pending \in BOOLEAN
  /\ might_block \in BOOLEAN
  /\ data_in_channel \in 0..MAX_DATA
  /\ woken \in BOOLEAN
  /\ reactor_pc \in {"idle", "set_might_block", "check_pending",
                      "blocked", "drain_channel"}
  /\ producer_pc \in [Producers -> {"idle", "pushed", "swapped",
                                     "checked_mb", "done"}]
  /\ was_pending \in [Producers -> BOOLEAN]
  /\ saw_might_block \in [Producers -> BOOLEAN]

\* -----------------------------------------------------------------------
\* Producer actions (notify() decomposed into atomic steps)
\*
\* Real code in NotifyingSender::send() + ChannelNotifier::notify():
\*   1. crossbeam_channel::send(data)             — ProducerPush
\*   2. pending.swap(true, SeqCst)                — ProducerSwapPending
\*   3. might_block.load(SeqCst)                  — ProducerCheckMightBlock
\*   4. if mb AND !was_pending: write(eventfd, 1) — ProducerWriteEventfd
\*      else: return                              — ProducerSkipEventfd
\*   5. return to idle                            — ProducerDone
\* -----------------------------------------------------------------------

\* Step 1: Push data to channel. Precondition: channel not full, producer idle.
ProducerPush(p) ==
  /\ producer_pc[p] = "idle"
  /\ data_in_channel < MAX_DATA
  /\ data_in_channel' = data_in_channel + 1
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "pushed"]
  /\ UNCHANGED <<pending, might_block, woken, reactor_pc,
                  was_pending, saw_might_block>>

\* Step 2: pending.swap(true, SeqCst) — atomically set pending, capture old value.
ProducerSwapPending(p) ==
  /\ producer_pc[p] = "pushed"
  /\ was_pending' = [was_pending EXCEPT ![p] = pending]
  /\ pending' = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "swapped"]
  /\ UNCHANGED <<might_block, data_in_channel, woken, reactor_pc,
                  saw_might_block>>

\* Step 3: might_block.load(SeqCst) — read reactor's flag.
ProducerCheckMightBlock(p) ==
  /\ producer_pc[p] = "swapped"
  /\ saw_might_block' = [saw_might_block EXCEPT ![p] = might_block]
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "checked_mb"]
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken, reactor_pc,
                  was_pending>>

\* Step 4a: Write eventfd — if might_block was true AND this producer did the
\* false->true transition on pending (coalescing: only first signaler writes).
ProducerWriteEventfd(p) ==
  /\ producer_pc[p] = "checked_mb"
  /\ saw_might_block[p] = TRUE
  /\ was_pending[p] = FALSE
  /\ woken' = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "done"]
  /\ UNCHANGED <<pending, might_block, data_in_channel, reactor_pc,
                  was_pending, saw_might_block>>

\* Step 4b: Skip eventfd write — either reactor wasn't blocking,
\* or another producer already transitioned pending (coalescing).
ProducerSkipEventfd(p) ==
  /\ producer_pc[p] = "checked_mb"
  /\ \/ saw_might_block[p] = FALSE
     \/ was_pending[p] = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "done"]
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken, reactor_pc,
                  was_pending, saw_might_block>>

\* Step 5: Return to idle — producer can push again.
ProducerDone(p) ==
  /\ producer_pc[p] = "done"
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "idle"]
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken, reactor_pc,
                  was_pending, saw_might_block>>

\* -----------------------------------------------------------------------
\* Reactor actions (poll_dispatch decomposed into atomic steps)
\*
\* Reactor flow (FIXED version):
\*   A. "idle": drain CQ. If eventfd CQE found -> dispatch -> drain_channel.
\*   B. If no events: might_block.store(true) -> check pending
\*   C. If pending: clear_pending, drain_channel (FIX: was missing)
\*   D. Else: block -> wakeup -> clear_pending, drain_channel
\* -----------------------------------------------------------------------

\* Reactor is idle: represents the top of poll_dispatch loop.
\* If eventfd was written (woken=TRUE), the reactor will find the eventfd CQE
\* in its initial CQ drain and dispatch it.
ReactorDispatchEventfd ==
  /\ reactor_pc = "idle"
  /\ woken = TRUE
  /\ woken' = FALSE          \* read the eventfd counter
  /\ pending' = FALSE        \* clear_pending() called in dispatch_cqe
  /\ reactor_pc' = "drain_channel"
  /\ UNCHANGED <<might_block, data_in_channel,
                  producer_pc, was_pending, saw_might_block>>

\* Reactor decides to try blocking (no completions, no eventfd CQE).
\* Sets might_block=true before checking pending flags.
ReactorSetMightBlock ==
  /\ reactor_pc = "idle"
  /\ woken = FALSE           \* no eventfd CQE in initial drain
  /\ reactor_pc' = "set_might_block"
  /\ might_block' = TRUE
  /\ UNCHANGED <<pending, data_in_channel, woken,
                  producer_pc, was_pending, saw_might_block>>

\* Reactor checks all pending flags (SeqCst load).
\* This is an intermediate step — the actual branch happens next.
ReactorCheckPending ==
  /\ reactor_pc = "set_might_block"
  /\ reactor_pc' = "check_pending"
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken,
                  producer_pc, was_pending, saw_might_block>>

\* FIXED: Reactor sees pending=true: abort block, clear might_block,
\* clear pending, and drain the channel.
ReactorAbortBlock ==
  /\ reactor_pc = "check_pending"
  /\ pending = TRUE
  /\ might_block' = FALSE
  /\ pending' = FALSE
  /\ reactor_pc' = "drain_channel"
  /\ UNCHANGED <<data_in_channel, woken,
                  producer_pc, was_pending, saw_might_block>>

\* Reactor sees pending=false: enter blocking wait.
\* Will unblock when eventfd fires (woken=TRUE).
ReactorBlock ==
  /\ reactor_pc = "check_pending"
  /\ pending = FALSE
  /\ reactor_pc' = "blocked"
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken,
                  producer_pc, was_pending, saw_might_block>>

\* Reactor wakes up from blocking wait — eventfd CQE arrived.
\* Clears might_block, reads eventfd, clears pending, drains channel.
ReactorWakeUp ==
  /\ reactor_pc = "blocked"
  /\ woken = TRUE
  /\ might_block' = FALSE
  /\ woken' = FALSE
  /\ pending' = FALSE
  /\ reactor_pc' = "drain_channel"
  /\ UNCHANGED <<data_in_channel,
                  producer_pc, was_pending, saw_might_block>>

\* Reactor drains channel: process all items (on_channel_ready).
ReactorDrainChannel ==
  /\ reactor_pc = "drain_channel"
  /\ data_in_channel' = 0
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<pending, might_block, woken,
                  producer_pc, was_pending, saw_might_block>>

\* -----------------------------------------------------------------------
\* Initial state
\* -----------------------------------------------------------------------

Init ==
  /\ pending = FALSE
  /\ might_block = FALSE
  /\ data_in_channel = 0
  /\ woken = FALSE
  /\ reactor_pc = "idle"
  /\ producer_pc = [p \in Producers |-> "idle"]
  /\ was_pending = [p \in Producers |-> FALSE]
  /\ saw_might_block = [p \in Producers |-> FALSE]

\* -----------------------------------------------------------------------
\* Next-state relation
\* -----------------------------------------------------------------------

ProducerAction(p) ==
  \/ ProducerPush(p)
  \/ ProducerSwapPending(p)
  \/ ProducerCheckMightBlock(p)
  \/ ProducerWriteEventfd(p)
  \/ ProducerSkipEventfd(p)
  \/ ProducerDone(p)

ReactorAction ==
  \/ ReactorDispatchEventfd
  \/ ReactorSetMightBlock
  \/ ReactorCheckPending
  \/ ReactorAbortBlock
  \/ ReactorBlock
  \/ ReactorWakeUp
  \/ ReactorDrainChannel

Next ==
  \/ \E p \in Producers : ProducerAction(p)
  \/ ReactorAction

\* -----------------------------------------------------------------------
\* Fairness — weak fairness on all actions (needed for liveness)
\* -----------------------------------------------------------------------

Fairness ==
  /\ \A p \in Producers :
       /\ WF_vars(ProducerPush(p))
       /\ WF_vars(ProducerSwapPending(p))
       /\ WF_vars(ProducerCheckMightBlock(p))
       /\ WF_vars(ProducerWriteEventfd(p))
       /\ WF_vars(ProducerSkipEventfd(p))
       /\ WF_vars(ProducerDone(p))
  /\ WF_vars(ReactorDispatchEventfd)
  /\ WF_vars(ReactorSetMightBlock)
  /\ WF_vars(ReactorCheckPending)
  /\ WF_vars(ReactorAbortBlock)
  /\ WF_vars(ReactorBlock)
  /\ WF_vars(ReactorWakeUp)
  /\ WF_vars(ReactorDrainChannel)

Spec == Init /\ [][Next]_vars /\ Fairness

\* -----------------------------------------------------------------------
\* Safety properties
\* -----------------------------------------------------------------------

\* The reactor never blocks when data exists and no eventfd will arrive.
NoDeadBlock ==
  (reactor_pc = "blocked" /\ data_in_channel > 0) =>
    \/ woken = TRUE
    \/ \E p \in Producers :
         producer_pc[p] \in {"pushed", "swapped", "checked_mb"}

\* -----------------------------------------------------------------------
\* Liveness properties
\* -----------------------------------------------------------------------

\* NoLostWakeup: if data exists in the channel, it eventually gets drained.
\* This is THE critical property — a violation means a hung reactor.
NoLostWakeup == [](data_in_channel > 0 => <>(data_in_channel = 0))

\* ReactorProgress: the reactor always eventually returns to idle.
ReactorProgress == []<>(reactor_pc = "idle")

====
