import os
import pytest
from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_health():
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json()["status"] == "ok"


def test_products_pagination_sorting():
    r = client.get("/products", params={
        "page": 1, "size": 5, "sort": "price", "direction": "desc",
    })
    assert r.status_code == 200
    body = r.json()
    assert len(body["items"]) <= 5
    prices = [float(p["price"]) for p in body["items"]]
    assert prices == sorted(prices, reverse=True)


def test_products_filter_category_and_search():
    r = client.get("/products", params={"category_id": 1, "search": "Mac"})
    assert r.status_code == 200
    for p in r.json()["items"]:
        assert p["category_id"] == 1


def test_orders_pagination_and_filter():
    r = client.get("/orders", params={
        "page": 1, "size": 5, "status": "delivered",
        "sort": "created_at", "direction": "desc",
    })
    assert r.status_code == 200
    body = r.json()
    assert body["meta"]["page"] == 1
    for o in body["items"]:
        assert o["status"] == "delivered"


def test_create_customer_validation():
    r = client.post("/customers", json={"email": "bad", "full_name": "X"})
    assert r.status_code == 422


def test_customer_crud():
    payload = {"email": f"crud_{os.getpid()}@example.com",
               "full_name": "CRUD Test", "phone": "+79990000001"}
    r = client.post("/customers", json=payload)
    assert r.status_code == 201
    cid = r.json()["customer_id"]

    r = client.get(f"/customers/{cid}")
    assert r.status_code == 200
    assert r.json()["email"] == payload["email"]

    r = client.put(f"/customers/{cid}", json={
        "email": payload["email"], "full_name": "CRUD Updated", "phone": None,
    })
    assert r.status_code == 200
    assert r.json()["full_name"] == "CRUD Updated"

    r = client.delete(f"/customers/{cid}")
    assert r.status_code == 204

    r = client.get(f"/customers/{cid}")
    assert r.status_code == 404


def test_place_and_pay_unknown_customer():
    r = client.post("/orders/place-and-pay", json={
        "customer_id": 999999,
        "delivery_address": "Москва, тест 1",
        "items": [{"product_id": 1, "quantity": 1}],
        "payment_method": "card",
    })
    assert r.status_code in (400, 404, 409)


def test_place_and_pay_success_and_cancel():
    r = client.post("/orders/place-and-pay", json={
        "customer_id": 1,
        "delivery_address": "Москва, e2e тест",
        "items": [{"product_id": 4, "quantity": 1}],
        "payment_method": "card",
    })
    assert r.status_code == 201
    order_id = r.json()["order_id"]

    r = client.get(f"/orders/{order_id}")
    assert r.status_code == 200
    assert r.json()["status"] == "paid"

    r = client.post(f"/orders/{order_id}/cancel")
    assert r.status_code == 200
    assert r.json()["status"] == "cancelled"


def test_place_and_pay_insufficient_stock():
    r = client.post("/orders/place-and-pay", json={
        "customer_id": 1,
        "delivery_address": "Москва, нет остатка",
        "items": [{"product_id": 1, "quantity": 999999}],
        "payment_method": "card",
    })
    assert r.status_code in (400, 409, 422)


def test_reports_revenue():
    r = client.get("/reports/revenue-by-category")
    assert r.status_code == 200
    data = r.json()
    assert isinstance(data, list)
    if data:
        assert "revenue" in data[0]


def test_reports_rfm():
    r = client.get("/reports/rfm")
    assert r.status_code == 200
    data = r.json()
    assert isinstance(data, list)