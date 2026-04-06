from decimal import Decimal

from pydantic import BaseModel, Field


class AddItemRequest(BaseModel):
    product_id: int = Field(..., description="ID номенклатуры", gt=0)
    quantity: int = Field(..., description="Количество", gt=0)


class OrderItemResponse(BaseModel):
    id: int
    order_id: int
    product_id: int
    quantity: int
    price: Decimal

    model_config = {"from_attributes": True}


class ErrorResponse(BaseModel):
    detail: str
