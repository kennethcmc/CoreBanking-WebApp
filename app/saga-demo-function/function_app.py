"""
SAGA Demo — Durable Functions (Python v2 model) with Durable Task Scheduler (DTS).

Flow:
    Service Bus queue message
        |
        v
    sb_starter (SB trigger + @durable_client_input)
        |
        v  starts a new orchestration instance
    saga_orchestrator (runs Task A -> B -> C; on any failure, compensates in REVERSE order)
        |
        +--> task_a            <-- compensated by task_a_compensate
        +--> task_b            <-- compensated by task_b_compensate
        +--> task_c            <-- compensated by task_c_compensate

Failure demo:
    Send a message like {"transaction_id": "txn-123", "fail_at": "task_b"}.
    task_b will raise; task_a will be compensated; task_c will not run.

Observability:
    Task Hub Dashboard (DTS resource blade in the Azure Portal) shows each
    orchestration instance, its history, and compensation events.
"""

import json
import logging
import random
from datetime import timedelta

import azure.durable_functions as df
import azure.functions as func
from azure.durable_functions import RetryOptions

app = df.DFApp(http_auth_level=func.AuthLevel.ANONYMOUS)


# ==========================================================================
# 1. STARTER - listens to the Service Bus queue and kicks off an orchestration
# ==========================================================================
@app.service_bus_queue_trigger(
    arg_name="msg",
    queue_name="%SAGA_QUEUE_NAME%",
    connection="ServiceBusConnection",  # MI-based (ServiceBusConnection__fullyQualifiedNamespace)
)
@app.durable_client_input(client_name="client")
async def sb_starter(
    msg: func.ServiceBusMessage,
    client: df.DurableOrchestrationClient,
):
    body = msg.get_body().decode("utf-8")
    try:
        payload = json.loads(body)
    except json.JSONDecodeError:
        logging.error("Invalid JSON in Service Bus message: %s", body)
        raise

    logging.info("SAGA starter received payload=%s", payload)
    instance_id = await client.start_new(
        orchestration_function_name="saga_orchestrator",
        client_input=payload,
    )
    logging.info(
        "Started SAGA orchestration instance_id=%s transaction_id=%s",
        instance_id,
        payload.get("transaction_id", "unknown"),
    )


# ==========================================================================
# 2. ORCHESTRATOR - SAGA with compensation on failure
# ==========================================================================
@app.orchestration_trigger(context_name="context")
def saga_orchestrator(context: df.DurableOrchestrationContext):
    input_data = context.get_input() or {}
    transaction_id = input_data.get("transaction_id", "unknown")

    # Tracks successfully completed tasks so we can compensate them in reverse order on failure.
    completed: list[tuple[str, dict]] = []

    # -----------------------------------------------------------------------
    # OPT-IN retry policy (demo: simulate a flaky downstream API).
    # Only active when the incoming message contains "max_attempts".
    # Default: no retry (activity failure → immediate compensation).
    # -----------------------------------------------------------------------
    retry_options = None
    if input_data.get("max_attempts"):
        retry_options = RetryOptions(
            first_retry_interval_in_milliseconds=input_data.get("retry_interval_ms", 10_000),
            max_number_of_attempts=input_data["max_attempts"],
        )

    def call_task(name, payload):
        """Return an activity Task — wrapped in the retry policy if configured."""
        if retry_options:
            return context.call_activity_with_retry(name, retry_options, payload)
        return context.call_activity(name, payload)

    # -----------------------------------------------------------------------
    # OPT-IN durable timer pause (demo: state preserved in DTS during the wait).
    # Only active when the incoming message contains "pause_before".
    # Default: no pause.
    # -----------------------------------------------------------------------
    def pause_before(task_name):
        """Return a durable timer Task to pause before this task, or None."""
        if input_data.get("pause_before") == task_name:
            seconds = input_data.get("pause_seconds", 60)
            deadline = context.current_utc_datetime + timedelta(seconds=seconds)
            return context.create_timer(deadline)
        return None

    try:
        # --------- Task A ---------
        timer = pause_before("task_a")
        if timer:
            yield timer
        result_a = yield call_task("task_a", input_data)
        completed.append(("task_a", result_a))

        # --------- Task B ---------
        timer = pause_before("task_b")
        if timer:
            yield timer
        result_b = yield call_task(
            "task_b",
            {"transaction_id": transaction_id, "input": input_data, "from_a": result_a},
        )
        completed.append(("task_b", result_b))

        # --------- Task C ---------
        timer = pause_before("task_c")
        if timer:
            yield timer
        result_c = yield call_task(
            "task_c",
            {"transaction_id": transaction_id, "input": input_data, "from_b": result_b},
        )
        completed.append(("task_c", result_c))

        return {
            "status": "success",
            "transaction_id": transaction_id,
            "results": {"task_a": result_a, "task_b": result_b, "task_c": result_c},
        }

    except Exception as exc:  # Any activity failure triggers compensation.
        compensations = []
        for task_name, original_result in reversed(completed):
            try:
                comp_result = yield context.call_activity(
                    f"{task_name}_compensate",
                    {"transaction_id": transaction_id, "original_result": original_result},
                )
                compensations.append(
                    {"task": task_name, "outcome": "compensated", "detail": comp_result}
                )
            except Exception as comp_exc:
                # Compensation failures are serious but we continue to compensate everything else.
                compensations.append(
                    {"task": task_name, "outcome": "compensation_failed", "error": _clean_error(comp_exc)}
                )

        return {
            "status": "compensated",
            "transaction_id": transaction_id,
            "error": _clean_error(exc),
            "completed_before_failure": [t[0] for t in completed],
            "compensations": compensations,
        }


# ==========================================================================
# 3. ACTIVITIES - dummy work simulating a 3-step distributed transaction
# ==========================================================================
def _maybe_fail(flags: dict, current_task: str) -> None:
    """Raise if the incoming payload says this task should fail (for demo)."""
    if flags.get("fail_at") == current_task:
        raise RuntimeError(f"Simulated failure in {current_task}")


def _clean_error(exc: Exception) -> str:
    """
    Extract a readable one-line error message from a Durable Functions exception.

    Activity failures are wrapped in a Microsoft.Azure.WebJobs.Script.Workers.Rpc.RpcException
    whose str() dump includes the full Python traceback, .NET stack, and a JSON InnerException
    blob — ~2KB of noise. For business logs we only care about the root message (e.g.
    'RuntimeError: Simulated failure in task_b'), so we take the first newline-delimited line.
    """
    msg = str(exc)
    first_line = msg.split("\n", 1)[0].strip()
    return first_line or repr(exc)


@app.activity_trigger(input_name="payload")
def task_a(payload: dict) -> dict:
    """Task A - pretend to reserve inventory."""
    transaction_id = payload.get("transaction_id", "unknown")
    logging.info("Task A executing transaction_id=%s", transaction_id)
    _maybe_fail(payload, "task_a")
    return {
        "task": "task_a",
        "transaction_id": transaction_id,
        "reservation_id": f"inv-{random.randint(1000, 9999)}",
        "action": "reserved_inventory",
    }


@app.activity_trigger(input_name="payload")
def task_b(payload: dict) -> dict:
    """Task B - pretend to charge the credit card."""
    transaction_id = payload.get("transaction_id", "unknown")
    logging.info("Task B executing transaction_id=%s", transaction_id)
    _maybe_fail(payload.get("input", {}), "task_b")
    return {
        "task": "task_b",
        "transaction_id": transaction_id,
        "charge_id": f"chg-{random.randint(1000, 9999)}",
        "action": "charged_card",
    }


@app.activity_trigger(input_name="payload")
def task_c(payload: dict) -> dict:
    """Task C - pretend to send confirmation."""
    transaction_id = payload.get("transaction_id", "unknown")
    logging.info("Task C executing transaction_id=%s", transaction_id)
    _maybe_fail(payload.get("input", {}), "task_c")
    return {
        "task": "task_c",
        "transaction_id": transaction_id,
        "notification_id": f"msg-{random.randint(1000, 9999)}",
        "action": "sent_confirmation",
    }


# ==========================================================================
# 4. COMPENSATIONS - undo actions for each main task
# ==========================================================================
@app.activity_trigger(input_name="payload")
def task_a_compensate(payload: dict) -> dict:
    """Compensation for A - release the inventory reservation."""
    transaction_id = payload.get("transaction_id", "unknown")
    original = payload.get("original_result") or {}
    logging.info(
        "Compensating Task A transaction_id=%s reservation=%s",
        transaction_id,
        original.get("reservation_id"),
    )
    return {"action": "released_inventory", "reservation_id": original.get("reservation_id")}


@app.activity_trigger(input_name="payload")
def task_b_compensate(payload: dict) -> dict:
    """Compensation for B - refund the credit card charge."""
    transaction_id = payload.get("transaction_id", "unknown")
    original = payload.get("original_result") or {}
    logging.info(
        "Compensating Task B transaction_id=%s charge=%s",
        transaction_id,
        original.get("charge_id"),
    )
    return {"action": "refunded_charge", "charge_id": original.get("charge_id")}


@app.activity_trigger(input_name="payload")
def task_c_compensate(payload: dict) -> dict:
    """Compensation for C - send cancellation notice."""
    transaction_id = payload.get("transaction_id", "unknown")
    original = payload.get("original_result") or {}
    logging.info(
        "Compensating Task C transaction_id=%s notification=%s",
        transaction_id,
        original.get("notification_id"),
    )
    return {
        "action": "sent_cancellation",
        "original_notification_id": original.get("notification_id"),
    }
