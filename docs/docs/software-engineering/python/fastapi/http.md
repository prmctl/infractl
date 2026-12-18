

# Response

Generate Json Response
```python
from fastapi import FastAPI
from fastapi.responses import JSONResponse

app = FastAPI()

@app.get("/health")
def health():
    return JSONResponse(
        content={"status": "ok"},
        status_code=200,
        headers={"X-App-Version": "1.4.0"},
    )
```



Custom Status Code
```python
from fastapi import Response, status

@app.delete("/movies/{movie_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_movie(movie_id: int):
    movies.pop(movie_id, None)
    return Response(status_code=status.HTTP_204_NO_CONTENT)
```


Http Exception
```python
from fastapi import FastAPI, HTTPException

app = FastAPI()
movies = {1: {"id": 1, "title": "Joker"}}

@app.get("/movies/{movie_id}")
def get_movie(movie_id: int):
    if movie_id not in movies:
        raise HTTPException(status_code=404, detail="Movie not found")
    return movies[movie_id]
```




# Header

Add Header To Response
```python
from fastapi import FastAPI, Response

app = FastAPI()

@app.get("/health")
def health(response: Response):
    response.headers["X-App-Version"] = "1.4.0"
    return {"status": "ok"}
```



# Cookie

```python
@app.get("/promo")
def set_promo(response: Response):
    response.set_cookie(key="promo", value="WELCOME15", max_age=3600)
    return {"message": "promo code stored in a cookie"}
```
