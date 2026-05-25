"""Tenant Service - Multi-tenant Management API."""

from contextlib import asynccontextmanager
from typing import AsyncGenerator

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from services.tenant_service.api.v1 import tenants
from packages.shared.config import settings
from packages.shared.database import engine, create_tenant_schemas


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
    create_tenant_schemas()
    yield
    await engine.dispose()


app = FastAPI(
    title="Notion-SaaS Tenant Service",
    description="Multi-tenant management service",
    version="0.1.0",
    lifespan=lifespan,
    docs_url="/docs",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.CORS_ORIGINS,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.middleware("http")
async def tenant_context_middleware(request: Request, call_next):
    request.state.tenant_id = request.headers.get("X-Tenant-ID")
    return await call_next(request)


@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception):
    return JSONResponse(status_code=500, content={"detail": f"Internal server error: {str(exc)}"})


app.include_router(tenants.router, prefix="/api/v1/tenants", tags=["tenants"])


@app.get("/health")
async def health_check():
    return {"status": "healthy", "service": "tenant-service"}


@app.get("/")
async def root():
    return {"service": "Notion-SaaS Tenant Service", "version": "0.1.0", "docs": "/docs"}
