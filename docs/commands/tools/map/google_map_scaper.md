

```sh
git clone https://github.com/mahanaicoach/google-maps-scraper-kit.git
cd google-maps-scraper-kit
python3 scripts/engine.py start
```

```sh
python3 scripts/scrape.py \
  "مرکز خرید در تهران" --city "Tehran, Iran" --lang fa 
  --country ir --grid 4 --deep-scan --full 
  --out /home/parham/Documents/samyar/data/tehran/shopping_centers.csv
```
