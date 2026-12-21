from datetime import datetime
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import BaseModel, EmailStr, Field


NonNegativeInt = Annotated[int, Field(ge=0)]
PositiveInt = Annotated[int, Field(gt=0)]


class CustomerCreate(BaseModel):
    email: EmailStr
    full_name: str = Field(min_length=1, max_length=200)
    phone: str | None = Field(default=None, max_length=30)


class CustomerOut(BaseModel):
    customer_id: int
    email: str
    full_name: str
    phone: str | None
    created_at: datetime


class ProductCreate(BaseModel):
    name: str = Field(min_length=1, max_length=200)
    category_id: int
    manufacturer_id: int
    price: Decimal = Field(gt=0)
    stock_qty: NonNegativeInt = 0
    sku: str = Field(min_length=1, max_length=50)


class ProductOut(BaseModel):
    product_id: int
    name: str
    category_id: int
    manufacturer_id: int
    price: Decimal
    stock_qty: int
    sku: str


class OrderItemIn(BaseModel):
    product_id: int
    quantity: PositiveInt


class OrderCreate(BaseModel):
    customer_id: int
    delivery_address: str = Field(min_length=5, max_length=300)
    items: list[OrderItemIn] = Field(min_length=1)


class OrderPlacePay(BaseModel):
    customer_id: int
    delivery_address: str = Field(min_length=5, max_length=300)
    items: list[OrderItemIn] = Field(min_length=1)
    payment_method: Literal["card", "cash", "bank_transfer", "wallet"]


class OrderOut(BaseModel):
    order_id: int
    customer_id: int
    status: str
    delivery_address: str
    created_at: datetime
    total_amount: Decimal


class ReturnRequest(BaseModel):
    reason: str | None = None


class RfmRow(BaseModel):
    customer_id: int
    recency_days: int | None
    orders_count: int
    total_spent: Decimal | None
    r_score: int | None
    f_score: int | None
    m_score: int | None


class PageMeta(BaseModel):
    page: int
    size: int
    total: int
    pages: int


class ProductsPage(BaseModel):
    items: list[ProductOut]
    meta: PageMeta


class OrdersPage(BaseModel):
    items: list[OrderOut]
    meta: PageMeta