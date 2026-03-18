---- MODULE DekkerWakeupRelaxed ----
\* Experiments with weakened memory orderings on the Dekker wakeup protocol.
\*
\* In the SeqCst model (DekkerWakeupBehavioral.tla), each atomic load sees
\* the current value. Under weaker orderings, a thread may see a stale value.
\* We model this by allowing non-deterministic choice between the current
\* value and a stale value at specific loads.
\*
\* EXPERIMENT 1 (RELAXED_PENDING): is_pending() uses Relaxed instead of SeqCst.
\*   Reactor's pending check may see stale FALSE even if pending is TRUE.
\*   Result: TLC finds a lost wakeup (reactor blocks with pending=TRUE).
\*
\* EXPERIMENT 2 (RELAXED_MIGHT_BLOCK): might_block.store uses Release
\*   instead of SeqCst. Producer's might_block load may see stale FALSE.
\*   Result: TLC finds a lost wakeup (producer skips eventfd write when
\*   reactor is actually about to block).
\*
\* Both experiments confirm that SeqCst on BOTH sides is necessary.

EXTENDS Naturals, FiniteSets, TLC

CONSTANTS
  MAX_DATA,
  NUM_PRODUCERS,
  RELAXED_PENDING,       \* TRUE to weaken is_pending() to Relaxed
  RELAXED_MIGHT_BLOCK    \* TRUE to weaken might_block.store to Release

Producers == 1..NUM_PRODUCERS

VARIABLES
  pending, might_block, data_in_channel, woken,
  reactor_pc, producer_pc, was_pending, saw_might_block,
  reactor_saw_pending  \* what the reactor saw when checking pending

vars == <<pending, might_block, data_in_channel, woken,
          reactor_pc, producer_pc, was_pending, saw_might_block,
          reactor_saw_pending>>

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
  /\ reactor_saw_pending \in BOOLEAN

\* --- Producer actions ---

ProducerPush(p) ==
  /\ producer_pc[p] = "idle"
  /\ data_in_channel < MAX_DATA
  /\ data_in_channel' = data_in_channel + 1
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "pushed"]
  /\ UNCHANGED <<pending, might_block, woken, reactor_pc,
                  was_pending, saw_might_block, reactor_saw_pending>>

ProducerSwapPending(p) ==
  /\ producer_pc[p] = "pushed"
  /\ was_pending' = [was_pending EXCEPT ![p] = pending]
  /\ pending' = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "swapped"]
  /\ UNCHANGED <<might_block, data_in_channel, woken, reactor_pc,
                  saw_might_block, reactor_saw_pending>>

\* Under RELAXED_MIGHT_BLOCK, the producer may see a stale might_block=FALSE
\* even if the reactor just stored TRUE. This models Release/Acquire instead
\* of SeqCst: the store is visible to loads on the same variable (Acquire),
\* but the total order with other SeqCst ops is broken.
ProducerCheckMightBlock(p) ==
  /\ producer_pc[p] = "swapped"
  /\ IF RELAXED_MIGHT_BLOCK
     THEN \E v \in {might_block, FALSE} :  \* may see stale FALSE
            saw_might_block' = [saw_might_block EXCEPT ![p] = v]
     ELSE saw_might_block' = [saw_might_block EXCEPT ![p] = might_block]
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "checked_mb"]
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken, reactor_pc,
                  was_pending, reactor_saw_pending>>

ProducerWriteEventfd(p) ==
  /\ producer_pc[p] = "checked_mb"
  /\ saw_might_block[p] = TRUE
  /\ was_pending[p] = FALSE
  /\ woken' = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "done"]
  /\ UNCHANGED <<pending, might_block, data_in_channel, reactor_pc,
                  was_pending, saw_might_block, reactor_saw_pending>>

ProducerSkipEventfd(p) ==
  /\ producer_pc[p] = "checked_mb"
  /\ \/ saw_might_block[p] = FALSE
     \/ was_pending[p] = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "done"]
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken, reactor_pc,
                  was_pending, saw_might_block, reactor_saw_pending>>

ProducerDone(p) ==
  /\ producer_pc[p] = "done"
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "idle"]
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken, reactor_pc,
                  was_pending, saw_might_block, reactor_saw_pending>>

\* --- Reactor actions ---

ReactorDispatchEventfd ==
  /\ reactor_pc = "idle"
  /\ woken = TRUE
  /\ woken' = FALSE
  /\ pending' = FALSE
  /\ reactor_pc' = "drain_channel"
  /\ UNCHANGED <<might_block, data_in_channel,
                  producer_pc, was_pending, saw_might_block,
                  reactor_saw_pending>>

ReactorSetMightBlock ==
  /\ reactor_pc = "idle"
  /\ woken = FALSE
  /\ reactor_pc' = "set_might_block"
  /\ might_block' = TRUE
  /\ UNCHANGED <<pending, data_in_channel, woken,
                  producer_pc, was_pending, saw_might_block,
                  reactor_saw_pending>>

\* Under RELAXED_PENDING, the reactor may see stale pending=FALSE
\* even if a producer just set it to TRUE. This models Relaxed loads
\* which have no ordering guarantee.
ReactorCheckPending ==
  /\ reactor_pc = "set_might_block"
  /\ IF RELAXED_PENDING
     THEN \E v \in {pending, FALSE} :  \* may see stale FALSE
            reactor_saw_pending' = v
     ELSE reactor_saw_pending' = pending
  /\ reactor_pc' = "check_pending"
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken,
                  producer_pc, was_pending, saw_might_block>>

\* FIXED abort-block: drain channel when pending seen as TRUE.
ReactorAbortBlock ==
  /\ reactor_pc = "check_pending"
  /\ reactor_saw_pending = TRUE
  /\ might_block' = FALSE
  /\ pending' = FALSE
  /\ reactor_pc' = "drain_channel"
  /\ UNCHANGED <<data_in_channel, woken,
                  producer_pc, was_pending, saw_might_block,
                  reactor_saw_pending>>

ReactorBlock ==
  /\ reactor_pc = "check_pending"
  /\ reactor_saw_pending = FALSE
  /\ reactor_pc' = "blocked"
  /\ UNCHANGED <<pending, might_block, data_in_channel, woken,
                  producer_pc, was_pending, saw_might_block,
                  reactor_saw_pending>>

ReactorWakeUp ==
  /\ reactor_pc = "blocked"
  /\ woken = TRUE
  /\ might_block' = FALSE
  /\ woken' = FALSE
  /\ pending' = FALSE
  /\ reactor_pc' = "drain_channel"
  /\ UNCHANGED <<data_in_channel,
                  producer_pc, was_pending, saw_might_block,
                  reactor_saw_pending>>

ReactorDrainChannel ==
  /\ reactor_pc = "drain_channel"
  /\ data_in_channel' = 0
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<pending, might_block, woken,
                  producer_pc, was_pending, saw_might_block,
                  reactor_saw_pending>>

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
  /\ reactor_saw_pending = FALSE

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

NoDeadBlock ==
  (reactor_pc = "blocked" /\ data_in_channel > 0) =>
    \/ woken = TRUE
    \/ \E p \in Producers :
         producer_pc[p] \in {"pushed", "swapped", "checked_mb"}

====
