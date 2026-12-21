from decimal import Decimal
from typing import Any

from app.db import fetch_all, fetch_one, execute


SORTABLE_PRODUCTS = {
    "product_id": "p.product_id",
    "name": "p.name",
    "price": "p.price",
    "stock_qty": "p.stock_qty",
    "sku": "p.sku",
}

SORTABLE_ORDERS = {
    "order_id": "o.order_id",
    "created_at": "o.created_at",
    "total_amount": "o.total_amount",
    "status": "o.status",
}


def create_customer(email: str, full_name: str, phone: str | None) -> dict:
    row = fetch_one(
        """
        INSERT INTO customers (email, full_name, phone)
        VALUES (%s, %s, %s)
        RETURNING customer_id, email, full_name, phone, created_at
        """,
        (email, full_name, phone),
    )
    return row


def list_customers(page: int, size: int) -> tuple[list[dict], int]:
    total_row = fetch_one("SELECT COUNT(*) AS cnt FROM customers")
    rows = fetch_all(
        """
        SELECT customer_id, email, full_name, phone, created_at
        FROM customers
        ORDER BY customer_id
        LIMIT %s OFFSET %s
        """,
        (size, (page - 1) * size),
    )
    return rows, total_row["cnt"]


def get_customer(customer_id: int) -> dict | None:
    return fetch_one(
        """
        SELECT customer_id, email, full_name, phone, created_at
        FROM customers WHERE customer_id = %s
        """,
        (customer_id,),
    )


def update_customer(customer_id: int, full_name: str, phone: str | None) -> dict | None:
    return fetch_one(
        """
        UPDATE customers
           SET full_name = %s, phone = %s
         WHERE customer_id = %s
        RETURNING customer_id, email, full_name, phone, created_at
        """,
        (full_name, phone, customer_id),
    )


def delete_customer(customer_id: int) -> bool:
    row = fetch_one(
        "DELETE FROM customers WHERE customer_id = %s RETURNING customer_id",
        (customer_id,),
    )
    return row is not None


def create_product(name: str, category_id: int, manufacturer_id: int,
                   price: Decimal, stock_qty: int, sku: str) -> dict:
    return fetch_one(
        """
        INSERT INTO products (name, category_id, manufacturer_id,
                              price, stock_qty, sku)
        VALUES (%s, %s, %s, %s, %s, %s)
        RETURNING product_id, name, category_id, manufacturer_id,
                  price, stock_qty, sku
        """,
        (name, category_id, manufacturer_id, price, stock_qty, sku),
    )


def list_products(page: int, size: int, category_id: int | None,
                  min_price: Decimal | None, max_price: Decimal | None,
                  search: str | None, sort: str, direction: str) -> tuple[list[dict], int]:
    where = ["1=1"]
    params: list[Any] = []
    if category_id is not None:
        where.append("p.category_id = %s")
        params.append(category_id)
    if min_price is not None:
        where.append("p.price >= %s")
        params.append(min_price)
    if max_price is not None:
        where.append("p.price <= %s")
        params.append(max_price)
    if search:
        where.append("p.name ILIKE %s")
        params.append(f"%{search}%")

    order_col = SORTABLE_PRODUCTS.get(sort, "p.product_id")
    order_dir = "DESC" if direction.lower() == "desc" else "ASC"

    where_sql = " AND ".join(where)
    total_row = fetch_one(
        f"SELECT COUNT(*) AS cnt FROM products p WHERE {where_sql}", params
    )
    rows = fetch_all(
        f"""
        SELECT p.product_id, p.name, p.category_id, p.manufacturer_id,
               p.price, p.stock_qty, p.sku
        FROM products p
        WHERE {where_sql}
        ORDER BY {order_col} {order_dir}
        LIMIT %s OFFSET %s
        """,
        params + [size, (page - 1) * size],
    )
    return rows, total_row["cnt"]


def get_product(product_id: int) -> dict | None:
    return fetch_one(
        """
        SELECT product_id, name, category_id, manufacturer_id,
               price, stock_qty, sku
        FROM products WHERE product_id = %s
        """,
        (product_id,),
    )


def update_product(product_id: int, name: str, price: Decimal,
                   stock_qty: int) -> dict | None:
    return fetch_one(
        """
        UPDATE products
           SET name = %s, price = %s, stock_qty = %s
         WHERE product_id = %s
        RETURNING product_id, name, category_id, manufacturer_id,
                  price, stock_qty, sku
        """,
        (name, price, stock_qty, product_id),
    )


def delete_product(product_id: int) -> bool:
    row = fetch_one(
        "DELETE FROM products WHERE product_id = %s RETURNING product_id",
        (product_id,),
    )
    return row is not None


def list_orders(page: int, size: int, status: str | None,
                customer_id: int | None, sort: str, direction: str) -> tuple[list[dict], int]:
    where = ["1=1"]
    params: list[Any] = []
    if status:
        where.append("o.status = %s")
        params.append(status)
    if customer_id is not None:
        where.append("o.customer_id = %s")
        params.append(customer_id)

    order_col = SORTABLE_ORDERS.get(sort, "o.order_id")
    order_dir = "DESC" if direction.lower() == "desc" else "ASC"
    where_sql = " AND ".join(where)

    total_row = fetch_one(
        f"SELECT COUNT(*) AS cnt FROM orders o WHERE {where_sql}", params
    )
    rows = fetch_all(
        f"""
        SELECT o.order_id, o.customer_id, o.status, o.delivery_address,
               o.created_at, o.total_amount
        FROM orders o
        WHERE {where_sql}
        ORDER BY {order_col} {order_dir}
        LIMIT %s OFFSET %s
        """,
        params + [size, (page - 1) * size],
    )
    return rows, total_row["cnt"]


def get_order(order_id: int) -> dict | None:
    return fetch_one(
        """
        SELECT order_id, customer_id, status, delivery_address,
               created_at, total_amount
        FROM orders WHERE order_id = %s
        """,
        (order_id,),
    )


def call_fn_place_and_pay(customer_id: int, address: str,
                          items: list[dict], payment_method: str) -> int:
    row = fetch_one(
        "SELECT fn_place_and_pay_order(%s, %s, %s::jsonb, %s) AS order_id",
        (customer_id, address, _json(items), payment_method),
    )
    return int(row["order_id"]) if row and row["order_id"] is not None else 0


def call_sp_return_order(order_id: int, reason: str | None) -> None:
    execute("CALL sp_return_order(%s, %s)", (order_id, reason or "Возврат покупателем"))


def call_sp_create_order(customer_id: int, address: str,
                         items: list[dict]) -> int:
    row = fetch_one(
        "CALL sp_create_order(%s, %s, %s::jsonb, NULL)",
        (customer_id, address, _json(items)),
    )
    return row["p_order_id"] if row else 0


def call_sp_cancel_order(order_id: int) -> None:
    execute("CALL sp_cancel_order(%s)", (order_id,))


def _json(items: list[dict]) -> str:
    import json
    return json.dumps(items)


def analytics_revenue_by_category() -> list[dict]:
    return fetch_all(
        """
        SELECT cat.name AS category,
               SUM(oi.quantity * oi.unit_price) AS revenue,
               COUNT(DISTINCT o.order_id) AS orders_count
        FROM orders o
        JOIN order_items oi ON oi.order_id = o.order_id
        JOIN products p ON p.product_id = oi.product_id
        JOIN categories cat ON cat.category_id = p.category_id
        WHERE o.status <> 'cancelled'
        GROUP BY cat.name
        ORDER BY revenue DESC
        """
    )


def analytics_rfm(as_of: str | None) -> list[dict]:
    if as_of:
        return fetch_all(
            "SELECT * FROM fn_customer_rfm(%s::date)", (as_of,)
        )
    return fetch_all("SELECT * FROM fn_customer_rfm()")


def analytics_order_summary(order_id: int) -> dict | None:
    return fetch_one(
        """
        SELECT order_id, order_date, status, customer, total_amount,
               paid_amount, shipment_status, tracking_number
        FROM v_order_summary
        WHERE order_id = %s
        """,
        (order_id,),
    )