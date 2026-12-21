from decimal import Decimal
from typing import Any

import psycopg
from psycopg.rows import dict_row

from app import repositories as repo
from app.config import settings
from app.db import DbError, translate_pg_error, connection


def _is_retryable(exc: Exception) -> bool:
    sqlstate = getattr(exc, "sqlstate", None)
    return sqlstate in ("40001", "40P01")


def place_and_pay_order(customer_id: int, address: str,
                        items: list[dict], payment_method: str) -> dict:
    attempt = 0
    last_exc: Exception | None = None
    while attempt < settings.retry_attempts:
        attempt += 1
        try:
            with connection() as conn:
                with conn.cursor(row_factory=dict_row) as cur:
                    cur.execute(
                        "SELECT fn_place_and_pay_order(%s, %s, %s::jsonb, %s) AS order_id",
                        (customer_id, address, _json(items), payment_method),
                    )
                    row = cur.fetchone()
                    order_id = int(row["order_id"]) if row and row.get("order_id") is not None else 0
                conn.commit()
            if order_id <= 0:
                raise DbError("Order was not created", http_status=400)
            order = repo.get_order(order_id)
            if not order:
                raise DbError("Order not found after creation", http_status=500)
            return order
        except psycopg.Error as exc:
            last_exc = exc
            if _is_retryable(exc):
                continue
            raise translate_pg_error(exc)
    raise translate_pg_error(last_exc) if last_exc else DbError("Retry exhausted", http_status=409)


def return_order(order_id: int, reason: str | None) -> dict:
    try:
        repo.call_sp_return_order(order_id, reason)
        return repo.get_order(order_id)
    except psycopg.Error as exc:
        raise translate_pg_error(exc)


def cancel_order(order_id: int) -> dict:
    try:
        repo.call_sp_cancel_order(order_id)
        return repo.get_order(order_id)
    except psycopg.Error as exc:
        raise translate_pg_error(exc)


def rfm_report(as_of: str | None) -> list[dict]:
    try:
        return repo.analytics_rfm(as_of)
    except psycopg.Error as exc:
        raise translate_pg_error(exc)


def revenue_report() -> list[dict]:
    try:
        return repo.analytics_revenue_by_category()
    except psycopg.Error as exc:
        raise translate_pg_error(exc)


def _json(items: list[dict]) -> str:
    import json
    return json.dumps(items)