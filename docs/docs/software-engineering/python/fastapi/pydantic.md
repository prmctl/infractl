# Pydantic

Pydantic is a Python library for data modeling, validation, serialization, and parsing using type hints. FastAPI uses it to validate request data, serialize responses, and generate OpenAPI schemas.

> These notes use Pydantic V2 and Python 3.10+.

## 1. Defining a model

```python
from pydantic import BaseModel, Field

class Product(BaseModel):
    title: str
    price: float
    count: int
    in_stock: bool = True
    tags: list[str] = Field(default_factory=list)
    note: str | None = None
```

A field without a default value is required. A type that includes `None` is nullable, but is not necessarily optional to provide.


Use `default_factory` to generate a fresh default value for each instance, especially for collections.

## 2. Type conversion and strict mode

By default, Pydantic converts compatible input values to the declared types.

```python
class Item(BaseModel):
    count: int

item = Item(count="5")
print(item.count)  # 5 (int)
```

To reject a string instead of converting it:

```python
class StrictItem(BaseModel):
    count: int = Field(strict=True)

# StrictItem(count="5") raises ValidationError
```

Use `model_config = ConfigDict(strict=True)` (imported from `pydantic`) to enable strict mode for an entire model.

## 3. Nested models

A field can contain another Pydantic model or a collection of models.

```python
class Address(BaseModel):
    city: str
    street: str

class User(BaseModel):
    name: str
    address: Address

user = User(
    name="Sara",
    address={"city": "Tehran", "street": "Vali Asr"},
)
print(user.address.city)  # Tehran
```

Pydantic automatically validates the nested dictionary and creates an `Address` instance.

## 4. Validation errors

```python
from pydantic import ValidationError

try:
    User(name="prmctl")  # address is missing
except ValidationError as e:
    print(e.error_count())  # 1
    print(e.errors())      # Structured error details
```

`e.errors()` includes the error location (`loc`), message (`msg`), and type (`type`).

## 5. Field constraints

Use `Field` to define additional validation rules and schema metadata.

```python
class ProductIn(BaseModel):
    title: str = Field(min_length=3, max_length=50)
    price: float = Field(gt=0)
    count: int = Field(default=0, ge=0)
```

| Constraint | Meaning |
|---|---|
| `gt` / `ge` | Greater than / greater than or equal |
| `lt` / `le` | Less than / less than or equal |
| `min_length` / `max_length` | Minimum / maximum length |
| `pattern` | Regular expression pattern |
| `description` | Schema documentation, not a validation rule |

## 6. Custom validators

### field_validator

Validates or transforms an individual field. The default mode is `after`, which runs after built-in validation. Use `mode="before"` to preprocess raw input.

```python
from pydantic import BaseModel, Field, field_validator

class ProductIn(BaseModel):
    title: str = Field(min_length=3, max_length=50)
    price: float = Field(gt=0)

    @field_validator("title", mode="before")
    @classmethod
    def clean_title(cls, v):
        if isinstance(v, str):
            return v.strip()
        return v
```

Whitespace is removed before the length constraints are checked. Always return the validated or transformed value. Raise `ValueError` to report invalid input.

### model_validator

Validates relationships between multiple fields.

```python
from pydantic import BaseModel, model_validator

class PriceRange(BaseModel):
    minimum: float
    maximum: float

    @model_validator(mode="after")
    def check_range(self):
        if self.minimum > self.maximum:
            raise ValueError("minimum must not exceed maximum")
        return self
```

## 7. Serialization and deserialization

Serialization converts a model into a dictionary or JSON. Deserialization parses input into a validated model.

```python
user.model_dump()       # Python dictionary (nested models become dictionaries)
user.model_dump_json()  # JSON string
user.model_dump(mode="json")  # Dictionary with JSON-compatible values

User.model_validate({
    "name": "Sara",
    "address": {"city": "Tehran", "street": "Vali Asr"},
})

User.model_validate_json(user.model_dump_json())
```

Useful serialization options:

```python
user.model_dump(exclude={"address"})
user.model_dump(exclude_none=True)
user.model_dump(exclude_unset=True)
user.model_dump(exclude_defaults=True)
```

- `exclude_none`: excludes fields whose value is None.
- `exclude_unset`: excludes fields that were not explicitly provided.
- `exclude_defaults`: excludes fields whose value equals their default.

## 8. Model configuration

```python
from pydantic import BaseModel, ConfigDict

class Settings(BaseModel):
    model_config = ConfigDict(extra="forbid", validate_assignment=True)
    name: str
```

By default, unknown fields are ignored. `extra="forbid"` rejects them; `extra="allow"` keeps them. `validate_assignment=True` validates later attribute assignments. Default values are not validated by default; enable `validate_default=True` if needed.

# Pydantic in FastAPI

## 9. Request body validation

```python
from fastapi import FastAPI
from pydantic import BaseModel, Field

app = FastAPI()

class ProductIn(BaseModel):
    title: str = Field(min_length=3, max_length=50)
    price: float = Field(gt=0)

@app.post("/products", status_code=201)
def create_product(product: ProductIn):
    return product
```

FastAPI reads the JSON request body, validates it, and passes a `ProductIn` instance to the endpoint. Invalid request data normally produces HTTP 422 (Unprocessable Content). The model also appears in the generated API documentation at `/docs`.

Valid request:

```json
{"title": "Book", "price": 12.0}
```

Invalid request:

```json
{"title": "A", "price": -5}
```

## 10. Response models

Use `response_model` to validate, serialize, document, and filter outgoing data.

```python
from fastapi import FastAPI
from pydantic import BaseModel

app = FastAPI()

products = [
    {"id": 1, "title": "Pen", "price": 5.0, "cost": 2.0},
    {"id": 2, "title": "Book", "price": 12.0, "cost": 7.0},
]

class ProductOut(BaseModel):
    id: int
    title: str
    price: float

@app.get("/products", response_model=list[ProductOut])
def list_products():
    return products
```

Response:

```json
[
    {"id": 1, "title": "Pen", "price": 5.0},
    {"id": 2, "title": "Book", "price": 12.0}
]
```

The internal `cost` field is excluded. Invalid response data normally produces HTTP 500 because it indicates a server-side bug, unlike invalid request data (422).

FastAPI can also infer the response model from a return type annotation. Return models or dictionaries directly; do not return `model_dump_json()` as a normal response because it may be encoded again as a JSON string.

## 11. Separate input and output models

Use inheritance to share common fields while keeping API input and output separate.

```python
class ProductBase(BaseModel):
    title: str = Field(min_length=3, max_length=50)
    price: float = Field(gt=0)

class ProductCreate(ProductBase):
    pass

class ProductRead(ProductBase):
    id: int

@app.post("/items", response_model=ProductRead, status_code=201)
def create_item(product: ProductCreate):
    return {"id": 1, **product.model_dump()}
```

The ID is generated by the server, not required from the client. This example uses a hard-coded ID for demonstration only; a real application would persist the product in a database.

## 12. Partial updates (PATCH)

PATCH usually updates only the fields explicitly sent by the client.

```python
class ProductUpdate(BaseModel):
    title: str | None = Field(default=None, min_length=3, max_length=50)
    price: float | None = Field(default=None, gt=0)

@app.patch("/items/{item_id}", response_model=ProductRead)
def update_item(item_id: int, patch: ProductUpdate):
    from fastapi import HTTPException

    # Example stored product; no database persistence in this demo.
    if item_id != 1:
        raise HTTPException(status_code=404, detail="Product not found")
    stored = ProductRead(id=1, title="Book", price=12.0)
    changes = patch.model_dump(exclude_unset=True)
    if any(value is None for value in changes.values()):
        raise HTTPException(status_code=422, detail="Fields cannot be null")
    return ProductRead.model_validate({**stored.model_dump(), **changes})
```

`exclude_unset=True` distinguishes omitted fields from explicitly provided null values. Here null is rejected because the stored product requires non-null values. `model_copy(update=...)` is another common update method, but it does not validate the update data itself.

## 13. Working with ORM objects

Pydantic models are not database models. They can read attributes from ORM objects, such as SQLAlchemy instances.

```python
from pydantic import ConfigDict

class ProductRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    title: str
    price: float

# Given an existing ORM object named db_product:
# product = ProductRead.model_validate(db_product)
```

