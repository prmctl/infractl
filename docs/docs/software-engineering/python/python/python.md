

# UV : python package manager

## Usage

create new project

```sh
uv init my-project
```


install package

```sh
uv add fastapi uvicorn
```
OR

```sh
uv add requests pandas numpy
```
remove package

```sh
uv remove pandas
```


venv managment 

```sh
uv add requests
```


python version managment
```sh
uv python install 3.12
uv python install 3.13
```

show python versions

```sh
uv python list
```


### Run Project

run project

```sh
uv run main.py
```

run fastapi project

```sh
uv run uvicorn main:app --reload‍‍‍‍‍‍
```


## Installation

with pip

```sh
pip install uv
```

with sh
```sh
curl -LsSf https://astral.sh/uv/install.sh | sh
```


