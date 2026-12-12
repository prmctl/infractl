
# Python Development Tools

# uv

uv is a fast, all-in-one Python package and project manager written in Rust.

It can manage:

- Python versions
- Virtual environments
- Project dependencies
- Dependency resolution and lock files
- Python scripts
- CLI tools
- Project workspaces

Official documentation: https://docs.astral.sh/uv/

## Installation

Linux / macOS:

```sh
curl -LsSf https://astral.sh/uv/install.sh | sh
```

Update uv (standalone installation):

```sh
uv self update
```

## Manage Python Versions

List available and installed Python versions:

```sh
uv python list
```

List installed Python versions:

```sh
uv python list --only-installed
```

Install Python:

```sh
uv python install 3.12
uv python install 3.11 3.12 3.13
```

Find the Python executable path:

```sh
uv python find 3.12
```

Pin a Python version for the current project
(creates or updates the `.python-version` file):

```sh
uv python pin 3.12
```

Uninstall a uv-managed Python version:

```sh
uv python uninstall 3.12
```

## Create a Project

Create a new project:

```sh
uv init ai-agent --python 3.12
cd ai-agent
```

Initialize a project in the current directory:

```sh
uv init --python 3.12
```

Create a packaged project with a src layout:

```sh
uv init --package ai-agent --python 3.12
```

### Project Structure

```text
ai-agent/
├── .venv/
├── .python-version
├── .gitignore
├── pyproject.toml
├── uv.lock
├── main.py
└── README.md
```

The `.venv` directory and `uv.lock` file are
created when needed by commands such as
`uv add`, `uv sync`, or `uv run`.

### Important Files

- **pyproject.toml**:Project metadata, dependency requirements, Python version constraints, and tool configuration.
- **uv.lock**: Exact resolved dependency versions, including direct and transitive dependencies.
- **.python-version**: The preferred Python version for the project.
- **.venv/**: The project's isolated Python environment.

### pyproject.toml Example

```toml
[project]
name = "ai-agent"
version = "0.1.0"
requires-python = ">=3.12"

dependencies = [
    "fastapi",
    "uvicorn",
    "langgraph",
    "langchain-openai",
]

[dependency-groups]
dev = [
    "pytest",
    "ruff",
    "mypy",
]
```

## Manage Virtual Environments

Create a virtual environment:

```sh
uv venv
```

Create a virtual environment with a specific Python version:

```sh
uv venv --python 3.12
```

Activate the virtual environment (Linux / macOS):

```sh
source .venv/bin/activate
```

Deactivate the virtual environment:

```sh
deactivate
```

Note: Manual activation is not required when
using `uv run` in a uv-managed project.

## Manage Dependencies

### Add Dependencies

Add a dependency:

```sh
uv add fastapi
```

Add multiple dependencies:

```sh
uv add fastapi uvicorn
```

Add a specific version:

```sh
uv add "fastapi==0.115.0"
```

Add a dependency with version constraints:

```sh
uv add "fastapi>=0.115,<1.0"
```

Add a dependency with optional extras:

```sh
uv add "uvicorn[standard]"
```

Add AI development dependencies:

```sh
uv add fastapi uvicorn langgraph langchain-openai
uv add pydantic-settings
```

`uv add` updates `pyproject.toml`, resolves
dependencies, updates `uv.lock`, and synchronizes
the virtual environment by default.

### Development Dependencies

Add development-only dependencies:

```sh
uv add --dev pytest pytest-asyncio
uv add --dev ruff mypy httpx
```

Remove a development dependency:

```sh
uv remove --dev mypy
```

### Dependency Groups

Create a custom dependency group:

```sh
uv add --group test pytest pytest-asyncio
```

Install dependencies from a specific group:

```sh
uv sync --group test
```

Install all dependency groups:

```sh
uv sync --all-groups
```

### Update Dependencies

Update a specific dependency within its allowed version constraints:

```sh
uv lock --upgrade-package fastapi
uv sync
```

Update all dependencies within their allowed version constraints:

```sh
uv lock --upgrade
uv sync
```

Change a dependency's version constraint:

```sh
uv add "fastapi>=0.115,<1.0"
```

### Remove Dependencies

```sh
uv remove fastapi
```

### Inspect Dependencies

List installed packages:

```sh
uv pip list
```

Show package information:

```sh
uv pip show fastapi
```

Display the dependency tree:

```sh
uv tree
```

Display the reverse dependency tree:

```sh
uv tree --invert
```

Check installed dependency compatibility:

```sh
uv pip check
```

## Dependency Resolution and Synchronization

### uv lock

Resolve dependencies and create or update the lock file:

```sh
uv lock
```

### uv sync

Synchronize the virtual environment with the project's dependencies:

```sh
uv sync
```

Synchronize without modifying the lock file. Fail if the lock file is outdated:

```sh
uv sync --locked
```

Synchronize using the existing lock file without checking whether it matches pyproject.toml:

```sh
uv sync --frozen
```

Install dependencies without the dev group:

```sh
uv sync --no-dev
```

### Dependency Management Workflow

```text
pyproject.toml
      |
      | uv lock
      v
   uv.lock
      |
      | uv sync
      v
    .venv
      |
      | uv run
      v
Running Application
```

## uv add vs uv pip install

### uv add

```sh
uv add fastapi
```

- Installs the package.
- Updates pyproject.toml.
- Updates uv.lock.
- Manages project dependencies.

### uv pip install

```sh
uv pip install fastapi
```

- Installs the package into the target environment.
- Does not update pyproject.toml.
- Does not update uv.lock.

Packages installed using `uv pip install` may
be removed by `uv sync` if they are not declared
as project dependencies.

Use `uv add` for uv-managed projects.

## Run Applications

Run a Python file:

```sh
uv run main.py
```

Run the Python interpreter:

```sh
uv run python
```

Check the project's Python version:

```sh
uv run python --version
```

Find the project's Python executable:

```sh
uv run python -c "import sys; print(sys.executable)"
```

Run a FastAPI application:

```sh
uv run uvicorn main:app --reload
```

Run without synchronizing the environment:

```sh
uv run --no-sync main.py
```

## Run Tests

Install testing dependencies:

```sh
uv add --dev pytest pytest-asyncio httpx
```

Run all tests:

```sh
uv run pytest
```

Run tests with verbose output:

```sh
uv run pytest -v
```

Run a specific test file:

```sh
uv run pytest tests/test_main.py
```

## Code Quality

Install development tools:

```sh
uv add --dev ruff mypy
```

Format code:

```sh
uv run ruff format .
```

Check code formatting without modifying files:

```sh
uv run ruff format --check .
```

Lint code:

```sh
uv run ruff check .
```

Automatically fix supported lint errors:

```sh
uv run ruff check . --fix
```

Run static type checking:

```sh
uv run mypy .
```

## Run and Install CLI Tools

Run a tool in an isolated environment without adding it to the project:

```sh
uvx ruff check .
uvx ruff format .
```

Equivalent command:

```sh
uv tool run ruff check .
```

Install a CLI tool persistently:

```sh
uv tool install ruff
```

List installed tools:

```sh
uv tool list
```

Update installed tools:

```sh
uv tool upgrade --all
```

Uninstall a tool:

```sh
uv tool uninstall ruff
```

## Run Standalone Python Scripts

Run a script with a temporary dependency:

```sh
uv run --with httpx demo.py
```

Declare a dependency inside an existing script:

```sh
uv add --script demo.py httpx
```

Run the script:

```sh
uv run demo.py
```

## Work with Existing Projects

Clone an existing uv-managed project:

```sh
git clone <repository-url>
cd ai-agent
```

Install dependencies from the lock file:

```sh
uv sync --locked
```

Run the application:

```sh
uv run uvicorn main:app --reload
```

## Migrate from pip to uv

Initialize an existing project:

```sh
uv init
```

Import dependencies from requirements.txt:

```sh
uv add -r requirements.txt
```

Import development dependencies:

```sh
uv add --dev -r requirements-dev.txt
```

Export dependencies to requirements.txt:

```sh
uv export --format requirements-txt --no-dev --no-emit-project --output-file requirements.txt
```

## Git Configuration

Commit these files:

```text
pyproject.toml
uv.lock
.python-version
.gitignore
README.md
```

Do not commit virtual environments, caches,
or environment files containing secrets.

Example `.gitignore`:

```gitignore
.venv/
.env
.env.*
!.env.example

__pycache__/
*.pyc

.pytest_cache/
.ruff_cache/
.mypy_cache/

build/
dist/
*.egg-info/
```

## uv in Production

Install production dependencies:

```sh
uv sync --locked --no-dev
```

Run the application:

```sh
uv run --locked --no-dev uvicorn main:app --host 0.0.0.0 --port 8000
```

Run directly from an already synchronized
virtual environment (Linux / macOS):

```sh
.venv/bin/uvicorn main:app --host 0.0.0.0 --port 8000
```

Do not use `--reload` in production.

### Important Flags

- `--locked`: Fail if the lock file needs updating.
- `--frozen`: Use the existing lock file without
  checking whether it is up to date.
- `--no-dev`: Exclude the dev dependency group.
- `--no-sync`: Skip environment synchronization.

## Complete AI Agent Project Workflow

```sh
# Create project
uv init ai-agent --python 3.12

cd ai-agent

# Application dependencies
uv add fastapi "uvicorn[standard]"
uv add langgraph langchain-openai
uv add pydantic-settings

# Development dependencies
uv add --dev pytest pytest-asyncio httpx
uv add --dev ruff mypy
```

Run the application:

```sh
uv run uvicorn main:app --reload
```

Run development tools in another terminal:

```sh
# Run tests
uv run python -m pytest

# Format code
uv run ruff format .

# Lint code
uv run ruff check .

# Type checking
uv run mypy main.py
```

API documentation:

```text
http://127.0.0.1:8000/docs
```

## Manage Cache

Find the cache directory:

```sh
uv cache dir
```

Remove unused cache entries:

```sh
uv cache prune
```

Remove cached data for a specific package:

```sh
uv cache clean fastapi
```

Clear the entire cache:

```sh
uv cache clean
```

## uv Cheat Sheet

| Command | Description |
|---|---|
| uv init | Initialize a project |
| uv python install | Install Python |
| uv python pin | Pin a Python version |
| uv venv | Create a virtual environment |
| uv add | Add a dependency |
| uv add --dev | Add a development dependency |
| uv remove | Remove a dependency |
| uv lock | Resolve and lock dependencies |
| uv sync | Synchronize the environment |
| uv run | Run a command in the project environment |
| uv tree | Display the dependency tree |
| uv pip list | List installed packages |
| uvx | Run an isolated CLI tool |
| uv tool install | Install a CLI tool |
| uv cache clean | Clear cached data |


# venv

venv is a built-in Python module for creating
isolated virtual environments.

Each virtual environment has its own installed
packages, allowing different projects to use
different dependency versions.

venv does not manage Python installations
or dependency lock files.

## Create a Virtual Environment

```sh
mkdir ai-agent
cd ai-agent

python3 -m venv .venv
```

## Activate the Virtual Environment

Linux / macOS:

```sh
source .venv/bin/activate
```

## Verify the Environment

```sh
python --version

python -c "import sys; print(sys.executable)"

python -m pip --version
```

## Install Dependencies

```sh
python -m pip install fastapi uvicorn
python -m pip install langgraph langchain-openai
```

Install a specific version:

```sh
python -m pip install "fastapi==0.115.0"
```

Install development dependencies:

```sh
python -m pip install pytest ruff mypy
```

## List Installed Packages

```sh
python -m pip list
```

## Show Package Information

```sh
python -m pip show fastapi
```

## Remove a Package

```sh
python -m pip uninstall fastapi
```

## Update a Package

```sh
python -m pip install --upgrade fastapi
```

## Export Dependencies

```sh
python -m pip freeze > requirements.txt
```

Note: pip freeze records installed package
versions, including transitive dependencies.
It is not a full cross-platform lock file.

## Install Dependencies from a File

```sh
python -m pip install -r requirements.txt
```

## Run Without Activating venv

Linux / macOS:

```sh
.venv/bin/python main.py
```

## Deactivate the Virtual Environment

```sh
deactivate
```

## Delete the Virtual Environment

Linux / macOS:

```sh
rm -rf .venv
```

Never commit `.venv` to Git.


# Uvicorn

Uvicorn is an ASGI server for running
asynchronous Python web applications,
such as FastAPI and Starlette.

## Installation

Using uv:

```sh
uv add "uvicorn[standard]"
```

Using pip:

```sh
python -m pip install "uvicorn[standard]"
```

## Run the Server

Using an activated virtual environment:

```sh
uvicorn main:app --reload
```

Using uv:

```sh
uv run uvicorn main:app --reload
```

Using the Python interpreter:

```sh
python -m uvicorn main:app --reload
```

### Understanding main:app

```text
main:app
  |   |
  |   +-- FastAPI application object
  |
  +------ Python module (main.py)
```

For the following structure:

```text
project/
└── app/
    ├── __init__.py
    └── main.py
```

Run from the project root:

```sh
uv run uvicorn app.main:app --reload
```

## Development Server

```sh
uv run uvicorn main:app --host 127.0.0.1 --port 8000 --reload
```

## Production Server

```sh
uv run uvicorn main:app --host 0.0.0.0 --port 8000
```

## Multiple Workers

```sh
uv run uvicorn main:app --host 0.0.0.0 --port 8000 --workers 4
```

Each worker is a separate process with its own
memory and application state.

Choose the worker count based on CPU resources,
memory usage, and workload.

Do not combine `--reload` with `--workers`.

## Logging

```sh
uv run uvicorn main:app --log-level debug
```

Disable access logs:

```sh
uv run uvicorn main:app --no-access-log
```

## Important Flags

| Flag | Description |
|---|---|
| --host | Bind address |
| --port | Server port |
| --reload | Restart on code changes |
| --reload-dir | Directory to watch |
| --workers | Number of worker processes |
| --log-level | Logging level |
| --no-access-log | Disable access logs |
| --env-file | Load application environment variables |
| --factory | Treat the target as an application factory |

## FastAPI Documentation

```text
Swagger UI:
http://127.0.0.1:8000/docs

ReDoc:
http://127.0.0.1:8000/redoc

OpenAPI Schema:
http://127.0.0.1:8000/openapi.json
```


