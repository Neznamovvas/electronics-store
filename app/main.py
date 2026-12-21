from fastapi import FastAPI, HTTPException, Query, Request
from fastapi.responses import JSONResponse

from app import repositories as repo
from app import services
from app.config import settings
from app.db import DbError, fetch_one
from app.models import (
    CustomerCreate, CustomerOut,
    ProductCreate, ProductOut,
    OrderPlacePay, OrderOut,
    ReturnRequest, RfmRow,
    ProductsPage, OrdersPage, PageMeta,
)

app = FastAPI(title="Electronics Store API", version="1.0.0")


@app.exception_handler(DbError)
async def db_error_handler(request: Request, exc: DbError):
    return JSONResponse(
        status_code=exc.http_status,
        content={"error": exc.message, "sqlstate": exc.sqlstate},
    )


@app.get("/health")
def health():
    row = fetch_one("SELECT 1 AS ok")
    return {"status": "ok", "db": bool(row)}


@app.post("/customers", response_model=CustomerOut, status_code=201)
def create_customer(payload: CustomerCreate):
    return repo.create_customer(payload.email, payload.full_name, payload.phone)


@app.get("/customers")
def list_customers(page: int = Query(1, ge=1),
                   size: int = Query(20, ge=1, le=200)):
    items, total = repo.list_customers(page, size)
    return {"items": items,
            "meta": {"page": page, "size": size, "total": total,
                     "pages": (total + size - 1) // size}}


@app.get("/customers/{customer_id}", response_model=CustomerOut)
def get_customer(customer_id: int):
    row = repo.get_customer(customer_id)
    if not row:
        raise HTTPException(404, "customer not found")
    return row


@app.put("/customers/{customer_id}", response_model=CustomerOut)
def update_customer(customer_id: int, payload: CustomerCreate):
    row = repo.update_customer(customer_id, payload.full_name, payload.phone)
    if not row:
        raise HTTPException(404, "customer not found")
    return row


@app.delete("/customers/{customer_id}", status_code=204)
def delete_customer(customer_id: int):
    if not repo.delete_customer(customer_id):
        raise HTTPException(404, "customer not found")


@app.post("/products", response_model=ProductOut, status_code=201)
def create_product(payload: ProductCreate):
    return repo.create_product(
        payload.name, payload.category_id, payload.manufacturer_id,
        payload.price, payload.stock_qty, payload.sku,
    )


@app.get("/products", response_model=ProductsPage)
def list_products(
    page: int = Query(1, ge=1),
    size: int = Query(20, ge=1, le=200),
    category_id: int | None = None,
    min_price: float | None = None,
    max_price: float | None = None,
    search: str | None = None,
    sort: str = Query("product_id"),
    direction: str = Query("asc"),
):
    items, total = repo.list_products(
        page, size, category_id,
        Decimal(min_price) if min_price is not None else None,
        Decimal(max_price) if max_price is not None else None,
        search, sort, direction,
    )
    return {"items": items,
            "meta": {"page": page, "size": size, "total": total,
                     "pages": (total + size - 1) // size}}


@app.get("/products/{product_id}", response_model=ProductOut)
def get_product(product_id: int):
    row = repo.get_product(product_id)
    if not row:
        raise HTTPException(404, "product not found")
    return row


@app.put("/products/{product_id}", response_model=ProductOut)
def update_product(product_id: int, payload: ProductCreate):
    row = repo.update_product(product_id, payload.name, payload.price, payload.stock_qty)
    if not row:
        raise HTTPException(404, "product not found")
    return row


@app.delete("/products/{product_id}", status_code=204)
def delete_product(product_id: int):
    if not repo.delete_product(product_id):
        raise HTTPException(404, "product not found")


@app.get("/orders", response_model=OrdersPage)
def list_orders(
    page: int = Query(1, ge=1),
    size: int = Query(20, ge=1, le=200),
    status: str | None = None,
    customer_id: int | None = None,
    sort: str = Query("order_id"),
    direction: str = Query("desc"),
):
    items, total = repo.list_orders(page, size, status, customer_id, sort, direction)
    return {"items": items,
            "meta": {"page": page, "size": size, "total": total,
                     "pages": (total + size - 1) // size}}


@app.get("/orders/{order_id}", response_model=OrderOut)
def get_order(order_id: int):
    row = repo.get_order(order_id)
    if not row:
        raise HTTPException(404, "order not found")
    return row


@app.post("/orders/place-and-pay", response_model=OrderOut, status_code=201)
def place_and_pay(payload: OrderPlacePay):
    items = [i.model_dump() for i in payload.items]
    return services.place_and_pay_order(
        payload.customer_id, payload.delivery_address, items, payload.payment_method
    )


@app.post("/orders/{order_id}/return", response_model=OrderOut)
def return_order(order_id: int, payload: ReturnRequest):
    return services.return_order(order_id, payload.reason)


@app.post("/orders/{order_id}/cancel", response_model=OrderOut)
def cancel_order(order_id: int):
    return services.cancel_order(order_id)


@app.get("/reports/revenue-by-category")
def revenue_by_category():
    return services.revenue_report()


@app.get("/reports/rfm", response_model=list[RfmRow])
def rfm(as_of: str | None = None):
    return services.rfm_report(as_of)


@app.get("/reports/order-summary/{order_id}")
def order_summary(order_id: int):
    row = repo.analytics_order_summary(order_id)
    if not row:
        raise HTTPException(404, "order not found")
    return row


from decimal import Decimal

import traceback

@app.exception_handler(Exception)
async def unhandled_exception_handler(request, exc):
    print("UNHANDLED ERROR:", repr(exc))
    traceback.print_exc()
    return JSONResponse(status_code=500, content={"error": str(exc)})
