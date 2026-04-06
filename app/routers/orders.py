from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.models import Order, OrderItem, Product
from app.schemas import AddItemRequest, OrderItemResponse

router = APIRouter(prefix="/orders", tags=["orders"])


@router.post(
    "/{order_id}/items",
    response_model=OrderItemResponse,
    status_code=status.HTTP_200_OK,
    summary="Добавление товара в заказ",
    responses={
        404: {"description": "Заказ или товар не найден"},
        400: {"description": "Товар не в наличии"},
    },
)
async def add_item_to_order(
    order_id: int,
    body: AddItemRequest,
    db: AsyncSession = Depends(get_db),
) -> OrderItemResponse:
    """
    Добавление товара в заказ (пункт 3 ТЗ).

    - Принимает ID заказа, ID номенклатуры и количество.
    - Если товар уже есть в заказе — увеличивает количество.
    - Если товара нет в наличии — возвращает ошибку.
    """
    # 1. Проверяем существование заказа
    order = await db.get(Order, order_id)
    if order is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Заказ с id={order_id} не найден",
        )

    # 2. Получаем товар с блокировкой строки (FOR UPDATE) для защиты от гонок
    result = await db.execute(
        select(Product).where(Product.id == body.product_id).with_for_update()
    )
    product = result.scalar_one_or_none()

    if product is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Товар с id={body.product_id} не найден",
        )

    # 3. Проверяем наличие на складе
    if product.quantity <= 0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Товар '{product.name}' отсутствует на складе",
        )

    if product.quantity < body.quantity:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=(
                f"Недостаточное количество товара '{product.name}'. "
                f"Запрошено: {body.quantity}, доступно: {product.quantity}"
            ),
        )

    # 4. Ищем существующую позицию заказа
    result = await db.execute(
        select(OrderItem).where(
            OrderItem.order_id == order_id,
            OrderItem.product_id == body.product_id,
        )
    )
    existing_item = result.scalar_one_or_none()

    if existing_item is not None:
        # Товар уже в заказе — увеличиваем количество
        existing_item.quantity += body.quantity
        product.quantity -= body.quantity
        await db.commit()
        await db.refresh(existing_item)
        return existing_item

    # 5. Создаём новую позицию заказа
    new_item = OrderItem(
        order_id=order_id,
        product_id=body.product_id,
        quantity=body.quantity,
        price=product.price,
    )
    product.quantity -= body.quantity
    db.add(new_item)
    await db.commit()
    await db.refresh(new_item)
    return new_item
