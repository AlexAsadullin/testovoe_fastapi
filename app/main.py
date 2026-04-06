from fastapi import FastAPI

from app.routers.orders import router as orders_router

app = FastAPI(
    title="Shop API",
    description="Сервис управления заказами",
    version="1.0.0",
)

app.include_router(orders_router, prefix="/api/v1")
