
# Observability
app is data source and send three type of signals 


## Log
python have a standard package for manage loggs

```python
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("payments")

logger.info("payment started")
logger.warning("retrying once")
logger.error("payment gateway timed out")
```