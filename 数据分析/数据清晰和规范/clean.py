import os
import pandas as pd

BASE = os.path.dirname(os.path.abspath(__file__))   # .../数据清洗和规范
PARENT = os.path.dirname(BASE)                       # .../数据分析
DATA = os.path.join(PARENT, 'data')                  # 原始数据
OUT = os.path.join(PARENT, 'clean_data(self)')       # 清洗后的新数据
BAD = os.path.join(OUT, 'bad_records')               # 坏数据备查
os.makedirs(OUT, exist_ok=True)
os.makedirs(BAD, exist_ok=True)

order = pd.read_csv(
    os.path.join(DATA, 'order.csv'),
    encoding='utf-8-sig'
)

user = pd.read_csv(
    os.path.join(DATA, 'user.csv'),
    encoding='gbk'
)
order_raw = order.copy()
user_raw = user.copy()

order.columns = (
    order.columns
    .str.strip()
    .str.lower()
)

user.columns = (
    user.columns
    .str.strip()
    .str.lower()
)
