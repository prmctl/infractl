# Router

FastAPI uses `APIRouter` to organize related endpoints into separate modules. This makes large applications easier to maintain.

## Define Router

Create a router in a separate Python file.

```python
# routers/products.py
from fastapi import APIRouter

router = APIRouter()

@router.get("/products")
def list_products():
    return [{"id": 1, "title": "Pen"}]
```

### Include Router

A router must be included in the FastAPI application to expose its routes.

```python
# main.py
from fastapi import FastAPI
from routers.products import router

app = FastAPI()
app.include_router(router)
```

Run the application:

```bash
uvicorn main:app --reload
```

Open `/docs` to test the API.

## Define Route

A route connects an HTTP method and a URL path to a Python function (an endpoint or path operation function).

```python
@router.get("/products")
def list_products():
    return []
```

### HTTP Methods

| Method | Decorator | Common usage |
| --- | --- | --- |
| GET | `@router.get()` | Read data |
| POST | `@router.post()` | Create data |
| PUT | `@router.put()` | Replace data |
| PATCH | `@router.patch()` | Partially update data |
| DELETE | `@router.delete()` | Delete data |

### Path Parameter

A path parameter is a variable inside the URL path. It is always required.

```python
@router.get("/products/{product_id}")
def get_product(product_id: int):
    return {"id": product_id}
```

Request: `GET /products/10`

FastAPI converts `product_id` to an integer. Invalid values return HTTP 422 by default.

Use `Path` to define additional validation rules:

```python
from typing import Annotated
from fastapi import Path

@router.get("/products/{product_id}")
def get_product(product_id: Annotated[int, Path(gt=0)]):
    return {"id": product_id}
```

This example replaces the previous route.

### Query Parameter

Query parameters appear after `?` in a URL. Multiple parameters are separated by `&`.

```python
@router.get("/products")
def list_products(skip: int = 0, limit: int = 10, q: str | None = None):
    return {"skip": skip, "limit": limit, "q": q}
```

Request: `GET /products?skip=0&limit=5&q=pen`

A query parameter without a default value is required. A parameter with a default value can be omitted.

Use `Query` for validation:

```python
from typing import Annotated
from fastapi import Query

@router.get("/products")
def list_products(
    skip: Annotated[int, Query(ge=0)] = 0,
    limit: Annotated[int, Query(ge=1, le=100)] = 10,
    q: Annotated[str | None, Query(min_length=2)] = None,
):
    return {"skip": skip, "limit": limit, "q": q}
```

### Request Body

A Pydantic model parameter is normally interpreted as a request body.

```python
from pydantic import BaseModel

class ProductIn(BaseModel):
    title: str
    price: float

@router.post("/products", status_code=201)
def create_product(product: ProductIn):
    return product
```

FastAPI can use path parameters, query parameters, and a request body in the same endpoint.

## Router Configuration

### Prefix

A prefix is added to every route in a router.

```python
router = APIRouter(prefix="/products")

@router.get("/")
def list_products():
    return []

@router.get("/{product_id}")
def get_product(product_id: int):
    return {"id": product_id}
```

The final paths are `/products/` and `/products/{product_id}`.

A prefix must start with `/` and must not end with `/`.

You can also add a prefix when including a router:

```python
app.include_router(router, prefix="/api/v1")
```

The final path becomes `/api/v1/products/`.

### Tags

Tags group endpoints in the OpenAPI documentation (Swagger UI).

```python
router = APIRouter(prefix="/products", tags=["Products"])
```

Tags do not change URLs or enforce permissions.

### Shared Dependencies

Dependencies can run before endpoints to perform shared tasks such as authentication or header validation.

```python
from typing import Annotated
from fastapi import APIRouter, Depends, Header, HTTPException

def verify_token(x_token: Annotated[str, Header()]):
    if x_token != "demo-token":
        raise HTTPException(status_code=401, detail="Invalid token")

router = APIRouter(
    prefix="/products",
    tags=["Products"],
    dependencies=[Depends(verify_token)],
)

@router.get("/")
def list_products():
    return []
```

Every endpoint in this router requires the `X-Token` header. A missing required header returns 422; an incorrect token returns 401 in this example.

This hard-coded token is only for learning, not production authentication.

Router-level dependencies execute but their return values are not passed directly to endpoint functions. To access a dependency's return value, declare it as an endpoint parameter using `Depends`.

Dependencies can be defined at application, router, or individual route level.

## Route Order

Define fixed paths before conflicting dynamic paths.

```python
@router.get("/products/latest")
def latest_product():
    return {"title": "Latest product"}

@router.get("/products/{product_id}")
def get_product(product_id: int):
    return {"id": product_id}
```

Otherwise, `/products/latest` may match the dynamic route first and cause a validation error.

## Complete Example

Project structure:

```text
app/
├── __init__.py
├── main.py
└── routers/
    ├── __init__.py
    ├── products.py
    └── users.py
```

```python
# app/routers/products.py
from typing import Annotated
from fastapi import APIRouter, HTTPException, Query
from pydantic import BaseModel, Field

router = APIRouter(prefix="/products", tags=["Products"])

class ProductIn(BaseModel):
    title: str = Field(min_length=3)
    price: float = Field(gt=0)

class ProductOut(ProductIn):
    id: int

products: list[ProductOut] = []

@router.get("/", response_model=list[ProductOut])
def list_products(limit: Annotated[int, Query(ge=1, le=100)] = 10):
    return products[:limit]

@router.get("/{product_id}", response_model=ProductOut)
def get_product(product_id: int):
    for product in products:
        if product.id == product_id:
            return product
    raise HTTPException(status_code=404, detail="Product not found")

@router.post("/", response_model=ProductOut, status_code=201)
def create_product(product: ProductIn):
    new_product = ProductOut(id=len(products) + 1, **product.model_dump())
    products.append(new_product)
    return new_product
```

```python
# app/routers/users.py
from fastapi import APIRouter

router = APIRouter(prefix="/users", tags=["Users"])

@router.get("/")
def list_users():
    return []
```

```python
# app/main.py
from fastapi import FastAPI
from app.routers import products, users

app = FastAPI()
app.include_router(products.router, prefix="/api/v1")
app.include_router(users.router, prefix="/api/v1")
```

Run from the directory containing `app/`:

```bash
uvicorn app.main:app --reload
```

| Method | URL |
| --- | --- |
| GET | `/api/v1/products/` |
| GET | `/api/v1/products/{product_id}` |
| POST | `/api/v1/products/` |
| GET | `/api/v1/users/` |

The example uses in-memory storage. Data is lost when the application restarts. ID generation is simplified for learning and is not suitable for concurrent production writes.

