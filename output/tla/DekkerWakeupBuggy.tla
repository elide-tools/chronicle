---- MODULE DekkerWakeupBuggy ----
\* Models the ORIGINAL (buggy) code where ReactorAbortBlock returns
\* to idle WITHOUT draining the channel or clearing pending.
\*
\* TLC finds a livelock: the reactor spins in abort-block forever
\* while data_in_channel > 0, violating NoLostWakeup.
\*
\* Counterexample trace (2 producers):
\*   1. P1 pushes data, swaps pending=TRUE, sees might_block=FALSE, returns
\*   2. Reactor sets might_block=TRUE, sees pending=TRUE, aborts block
\*   3. P2 pushes data, swaps pending=TRUE (was_pending=TRUE), skips eventfd
\*   4. Reactor clears pending=FALSE (via some path), then checks again
\*   5. No pending, no eventfd — reactor blocks with data in channel
\*
\* Alternatively, the simpler livelock:
\*   - pending stays TRUE forever, reactor abort-blocks forever,
\*     data is never drained.

EXTENDS Naturals, FiniteSets, TLC

CONSTANTS
  MAX_DATA,
  NUM_PRODUCERS

Producers == 1..NUM_PRODUCERS

VARIABLES
  pending, might_block, data_in_channel, woken,
  reactor_pc, producer_pc, was_pending, saw_might_block

vars == <<pending, might_block, data_in_channel, woken,
          reactor_pc, producer_pc, was_pending, saw_might_block>>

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

\* --- Producer actions (identical to fixed version) ---

ProducerPush(p) ==
  /\ producer_pc[p] = "idle"
  /\ data_in_channel < MAX_DATA
  /\ data_in_channel' = data_in_channel + 1
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "pushed"]
  /\ UNCHANGED <<pending, might_block, woken, reactor_pc,
                  was_pending, saw_might_block>>

ProducerSwapPending(p) ==
  /\ producer_pc[p] = "pushed"
  /\ was_pending' = [was_pending EXCEPT ![p] = pending]
  /\ pending' = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "swapped"]
  /\ UNCHANGED <<might_block, data_in_channel, woken, reactor_pc,
                  saw_might_block>>

ProducerCheckMightBlock(p) ==
  /\ producer_pc[p] = "swapped"
  /\ saw_might_block' = [saw_might_block EXCEPT ![p] = might_block]
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "checked_mb"]
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken, reactor_pc,
                  was_pending>>

ProducerWriteEventfd(p) ==
  /\ producer_pc[p] = "checked_mb"
  /\ saw_might_block[p] = TRUE
  /\ was_pending[p] = FALSE
  /\ woken' = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "done"]
  /\ UNCHANGED <<pending, might_block, data_in_channel, reactor_pc,
                  was_pending, saw_might_block>>

ProducerSkipEventfd(p) ==
  /\ producer_pc[p] = "checked_mb"
  /\ \/ saw_might_block[p] = FALSE
     \/ was_pending[p] = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "done"]
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken, reactor_pc,
                  was_pending, saw_might_block>>

ProducerDone(p) ==
  /\ producer_pc[p] = "done"
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "idle"]
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken, reactor_pc,
                  was_pending, saw_might_block>>

\* --- Reactor actions ---

ReactorDispatchEventfd ==
  /\ reactor_pc = "idle"
  /\ woken = TRUE
  /\ woken' = FALSE
  /\ pending' = FALSE
  /\ reactor_pc' = "drain_channel"
  /\ UNCHANGED <<might_block, data_in_channel,
                  producer_pc, was_pending, saw_might_block>>

ReactorSetMightBlock ==
  /\ reactor_pc = "idle"
  /\ woken = FALSE
  /\ reactor_pc' = "set_might_block"
  /\ might_block' = TRUE
  /\ UNCHANGED <<pending, data_in_channel, woken,
                  producer_pc, was_pending, saw_might_block>>

ReactorCheckPending ==
  /\ reactor_pc = "set_might_block"
  /\ reactor_pc' = "check_pending"
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken,
                  producer_pc, was_pending, saw_might_block>>

\* BUG: Abort block returns to idle WITHOUT draining channel or clearing pending.
\* This is faithful to the original code at queue_uring.rs:4612-4614.
ReactorAbortBlock ==
  /\ reactor_pc = "check_pending"
  /\ pending = TRUE
  /\ might_block' = FALSE
  /\ reactor_pc' = "idle"      \* <-- BUG: should go to drain_channel
  /\ UNCHANGED <<pending, data_in_channel, woken,   \* <-- BUG: pending not cleared
                  producer_pc, was_pending, saw_might_block>>

ReactorBlock ==
  /\ reactor_pc = "check_pending"
  /\ pending = FALSE
  /\ reactor_pc' = "blocked"
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken,
                  producer_pc, was_pending, saw_might_block>>

ReactorWakeUp ==
  /\ reactor_pc = "blocked"
  /\ woken = TRUE
  /\ might_block' = FALSE
  /\ woken' = FALSE
  /\ pending' = FALSE
  /\ reactor_pc' = "drain_channel"
  /\ UNCHANGED <<data_in_channel,
                  producer_pc, was_pending, saw_might_block>>

ReactorDrainChannel ==
  /\ reactor_pc = "drain_channel"
  /\ data_in_channel' = 0
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<pending, might_block, woken,
                  producer_pc, was_pending, saw_might_block>>

\* --- Spec ---

Init ==
  /\ pending = FALSE
  /\ might_block = FALSE
  /\ data_in_channel = 0
  /\ woken = FALSE
  /\ reactor_pc = "idle"
  /\ producer_pc = [p \in Producers |-> "idle"]
  /\ was_pending = [p \in Producers |-> FALSE]
  /\ saw_might_block = [p \in Producers |-> FALSE]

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

\* --- Properties ---

NoLostWakeup == [](data_in_channel > 0 => <>(data_in_channel = 0))
ReactorProgress == []<>(reactor_pc = "idle")

====
