from contextlib import contextmanager
from typing import Any, Iterable

import psycopg
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool

from app.config import settings


class DbError(Exception):
    def __init__(self, message: str, sqlstate: str | None = None,
                 http_status: int = 400):
        super().__init__(message)
        self.message = message
        self.sqlstate = sqlstate
        self.http_status = http_status


SQLSTATE_TO_HTTP = {
    "23505": 409,
    "23514": 422,
    "23503": 409,
    "23502": 422,
    "40001": 409,
    "40P01": 409,
    "P0001": 400,
    "22P02": 422,
}


def translate_pg_error(exc: Exception) -> DbError:
    sqlstate = getattr(exc, "sqlstate", None)
    msg = getattr(exc, "diag", None)
    text = msg.message_primary if msg and msg.message_primary else str(exc)
    http_status = SQLSTATE_TO_HTTP.get(sqlstate, 500)
    return DbError(text, sqlstate, http_status)


_pool: ConnectionPool | None = None


def get_pool() -> ConnectionPool:
    global _pool
    if _pool is None:
        _pool = ConnectionPool(
            conninfo=settings.database_url,
            min_size=settings.pool_min,
            max_size=settings.pool_max,
            kwargs={"row_factory": dict_row},
            open=True,
        )
    return _pool


@contextmanager
def connection():
    pool = get_pool()
    try:
        with pool.connection() as conn:
            yield conn
    except psycopg.Error as exc:
        raise translate_pg_error(exc)


def fetch_all(sql: str, params: Iterable[Any] | None = None) -> list[dict]:
    with connection() as conn:
        with conn.cursor() as cur:
            cur.execute(sql, tuple(params or ()))
            return cur.fetchall()


def fetch_one(sql: str, params: Iterable[Any] | None = None) -> dict | None:
    with connection() as conn:
        with conn.cursor() as cur:
            cur.execute(sql, tuple(params or ()))
            return cur.fetchone()


def execute(sql: str, params: Iterable[Any] | None = None) -> None:
    with connection() as conn:
        with conn.cursor() as cur:
            cur.execute(sql, tuple(params or ()))
        conn.commit()