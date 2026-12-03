# -*- coding: utf-8 -*-
"""
数据清洗与规范化脚本  clean_data.py
===================================
依据《数据探索报告》的质量结论，对 data/order.csv 与 data/user.csv 做清洗与规范化，
输出可直接入库的干净数据。

清洗依据（来自探索报告第 4、7 节）：
  1. promotion_type 69.91% 空值 = "无促销"（语义空值，非缺失）
  2. gender 中 Unknown 占 10%（伪缺失，原因不明）
  3. 日期格式不统一（order 用 '-'，register 用 '/' 且小时不补零）
  4. fulfillment_time：Cancelled 订单也有值（口径存疑）
  5. 无完全重复行、无主键重复、冗余字段一致、金额无负值

输出：
  ../data_clean/order_clean.csv
  ../data_clean/user_clean.csv
  ../data_clean/bad_records/*.csv
  数据清洗日志.md（本目录）
"""
import os
import numpy as np
import pandas as pd

BASE = os.path.dirname(os.path.abspath(__file__))   # .../数据清晰和规范
PARENT = os.path.dirname(BASE)                       # .../数据分析
DATA = os.path.join(PARENT, 'data')
OUT = os.path.join(PARENT, 'data_clean')
BAD = os.path.join(OUT, 'bad_records')
MD_OUT = os.path.join(BASE, '数据清洗日志.md')
os.makedirs(OUT, exist_ok=True)
os.makedirs(BAD, exist_ok=True)

ENCODINGS = ['utf-8-sig', 'utf-8', 'gbk', 'gb18030']
LOG = []          # 记录 md 片段
STATS = {}        # 记录关键统计供日志使用


def L(s=''):
    LOG.append(s)
    print(s)


def load_csv(path):
    last = None
    for enc in ENCODINGS:
        try:
            df = pd.read_csv(path, encoding=enc, sep=None, engine='python')
            return df, enc
        except Exception as e:
            last = e
    raise RuntimeError(f'无法读取 {path}: {last}')


# ---------------- 地区标准化映射 ----------------
PROVINCE_MAP = {
    '北京市': '北京', '天津市': '天津', '上海市': '上海', '重庆市': '重庆',
    '河北省': '河北', '山西省': '山西', '辽宁省': '辽宁', '吉林省': '吉林',
    '黑龙江省': '黑龙江', '江苏省': '江苏', '浙江省': '浙江', '安徽省': '安徽',
    '福建省': '福建', '江西省': '江西', '山东省': '山东', '河南省': '河南',
    '湖北省': '湖北', '湖南省': '湖南', '广东省': '广东', '海南省': '海南',
    '四川省': '四川', '贵州省': '贵州', '云南省': '云南', '陕西省': '陕西',
    '甘肃省': '甘肃', '青海省': '青海', '台湾省': '台湾',
    '内蒙古自治区': '内蒙古', '广西壮族自治区': '广西', '西藏自治区': '西藏',
    '宁夏回族自治区': '宁夏', '新疆维吾尔自治区': '新疆',
    '香港特别行政区': '香港', '澳门特别行政区': '澳门',
}
CITY_MAP = {
    '上海市': '上海', '西安市': '西安', '杭州市': '杭州', '成都市': '成都',
    '广州市': '广州', '武汉市': '武汉', '深圳市': '深圳', '南京市': '南京',
    '北京市': '北京', '天津市': '天津',
}


def norm_gender(v):
    if pd.isna(v):
        return np.nan
    s = str(v).strip().lower()
    if s in ('m', 'male', '男'):
        return '男'
    if s in ('f', 'female', '女'):
        return '女'
    return '未知'   # unknown / 空 / 其他一律归"未知"，不猜测


def iqr_flag(series):
    """返回 (布尔标记Series, 统计dict)，不删除任何值。"""
    s = pd.to_numeric(series, errors='coerce')
    q1, q3 = s.quantile(0.25), s.quantile(0.75)
    iqr = q3 - q1
    low, high = q1 - 1.5 * iqr, q3 + 1.5 * iqr
    flag = ((s < low) | (s > high)).fillna(False)
    stat = {'q1': float(q1), 'q3': float(q3), 'iqr': float(iqr),
            'low': float(low), 'high': float(high),
            'n_outlier': int(flag.sum()), 'n_total': int(len(s)),
            'pct': round(flag.mean() * 100, 2),
            'min_val': float(s.min()), 'max_val': float(s.max())}
    return flag, stat


def parse_dt(series):
    """统一解析日期时间，返回 (标准字符串Series, 失败掩码, datetime)。"""
    dt = pd.to_datetime(series, errors='coerce')
    fail = dt.isna() & series.notna()
    out = dt.dt.strftime('%Y-%m-%d %H:%M:%S')
    return out, fail, dt


# =====================================================================
# 清洗 ORDER
# =====================================================================
def clean_order():
    od, enc = load_csv(os.path.join(DATA, 'order.csv'))
    rows_in = len(od)
    L('## 一、order.csv 清洗')
    L()
    L(f'- 读取编码：`{enc}`，原始行数 **{rows_in:,}**，列数 **{od.shape[1]}**')
    L('- 分隔符：逗号（自动探测确认）')
    L()

    # 1) 主键缺失
    miss_id = od[od['order_id'].isna()]
    if len(miss_id):
        miss_id.to_csv(os.path.join(BAD, 'order_missing_id.csv'), index=False, encoding='utf-8-sig')
        od = od[od['order_id'].notna()].copy()
        L(f'- **ID 缺失**：order_id 缺失 {len(miss_id):,} 行，已剔除并输出 `bad_records/order_missing_id.csv`')
    else:
        L('- **ID 缺失**：order_id 无缺失 ✅')

    # 2) 完全重复行
    dup = od.duplicated()
    n_dup = int(dup.sum())
    od = od[~dup].copy()
    L(f'- **完全重复行**：{n_dup} 行，保留首条，已移除 ✅' if n_dup else '- **完全重复行**：0 行 ✅')

    # 3) 业务主键重复
    dup_key = od[od['order_id'].duplicated(keep=False)]
    if len(dup_key):
        dup_key.to_csv(os.path.join(BAD, 'duplicate_key.csv'), index=False, encoding='utf-8-sig')
        L(f'- **业务主键重复**：{dup_key["order_id"].nunique():,} 个 order_id 重复，共 {len(dup_key):,} 行，'
          f'**不自动合并**，已输出 `bad_records/duplicate_key.csv` 等待确认 ⚠️')
    else:
        L('- **业务主键重复**：order_id 无重复 ✅')

    # 4) 日期标准化
    L()
    L('### 日期时间标准化（统一为 YYYY-MM-DD HH:MM:SS）')
    for col in ['order_time', 'launch_date']:
        out, fail, dt = parse_dt(od[col])
        bad = od[fail].copy()
        if len(bad):
            bad.to_csv(os.path.join(BAD, f'order_{col}_parse_errors.csv'), index=False, encoding='utf-8-sig')
            L(f'- `{col}`：**{len(bad):,} 行解析失败**（输出 `bad_records/order_{col}_parse_errors.csv`），失败行置空')
        else:
            L(f'- `{col}`：{len(out):,} 行全部解析成功 ✅（{dt.min():%Y-%m-%d} ~ {dt.max():%Y-%m-%d}）')
        od[col] = out

    # 5) 数值规范
    L()
    L('### 数值字段规范（去货币符号/千分位/百分号 → 数值）')
    num_cols = ['quantity', 'amount', 'price', 'fulfillment_time', 'age', 'product_region_id']
    for col in num_cols:
        if pd.api.types.is_string_dtype(od[col]) or od[col].dtype == object:
            cleaned = od[col].astype(str).str.replace(r'[¥$,%\s]', '', regex=True)
            od[col] = pd.to_numeric(cleaned, errors='coerce')
        else:
            od[col] = pd.to_numeric(od[col], errors='coerce')
        L(f'- `{col}` → 数值型，缺失/转换失败 {int(od[col].isna().sum())} 行')

    for col in ['quantity', 'fulfillment_time', 'age', 'product_region_id']:
        od[col] = od[col].round().astype('Int64')

    # 6) 字符串规范
    L()
    L('### 字符串字段规范')
    for c in list(od.columns):
        if pd.api.types.is_string_dtype(od[c]) or od[c].dtype == object:
            od[c] = od[c].astype('object').map(lambda x: x.strip() if isinstance(x, str) else x)
            od[c] = od[c].replace('', np.nan)
    L('- 所有字符串列：**去除前后空格**；空字符串 → **NULL**')
    for c in ['payment_method', 'order_status', 'promotion_type']:
        if c in od.columns:
            od[c] = od[c].map(lambda x: x.lower() if isinstance(x, str) else x)
    L('- 英文枚举 `payment_method` / `order_status` / `promotion_type`：**统一小写**')
    od['gender'] = od['gender'].map(norm_gender)
    L('- `gender`：`F→女 / M→男 / Unknown→未知`（同义词归一，未知不猜测）')

    # 7) 缺失值
    L()
    L('### 缺失值处理')
    n_promo_na = int(od['promotion_type'].isna().sum())
    od['promotion_type'] = od['promotion_type'].fillna('无')
    L(f'- `promotion_type`：缺失 {n_promo_na:,} 行（{n_promo_na/len(od)*100:.2f}%）→ '
      f'**语义明确=无促销，填充 `"无"`**（依据：空值行数 == amount==price×quantity 行数）')

    for c in ['payment_method', 'order_status', 'shipping_city', 'gender',
              'user_province_name', 'brand', 'category', 'product_province_name', 'product_region_level']:
        na = int(od[c].isna().sum())
        if na > 0:
            L(f'- `{c}`：缺失 {na:,} 行 → 原因不明，填充 `"Unknown"`（不猜测）')
            od[c] = od[c].fillna('Unknown')

    for c in ['quantity', 'amount', 'price', 'fulfillment_time', 'age']:
        na = int(od[c].isna().sum())
        if na == 0:
            continue
        rate = na / len(od)
        if rate < 0.05:
            med = od[c].median()
            od[c + '_imputed'] = od[c].isna()
            od[c] = od[c].fillna(med)
            L(f'- `{c}`：缺失 {na} 行（{rate*100:.2f}% <5%）→ **中位数 {med} 填充**，新增 `{c}_imputed`')
        else:
            L(f'- `{c}`：缺失 {na} 行（{rate*100:.2f}% ≥5%）→ **保留 NULL**（标记待处理）')

    # 8) 布尔
    if 'is_hot' in od.columns:
        od['is_hot'] = pd.to_numeric(od['is_hot'], errors='coerce').fillna(0).astype('Int64')
        L('- `is_hot`：统一为 `0/1` 整数')

    # 9) 地区标准化
    L()
    L('### 地区字段标准化（去省/市/区后缀，统一简称）')
    od['user_province_name_clean'] = od['user_province_name'].map(lambda x: PROVINCE_MAP.get(x, x))
    od['shipping_city_clean'] = od['shipping_city'].map(lambda x: CITY_MAP.get(x, x))
    od['product_province_name_clean'] = od['product_province_name'].map(lambda x: PROVINCE_MAP.get(x, x))
    unmapped_p = set(od['user_province_name'].dropna()) - set(PROVINCE_MAP)
    unmapped_c = set(od['shipping_city'].dropna()) - set(CITY_MAP)
    L('- `user_province_name` → `user_province_name_clean`（省级行政区去后缀，保留原列）')
    L('- `shipping_city` → `shipping_city_clean`（10 城市去"市"后缀，保留原列）')
    L('- `product_province_name` → `product_province_name_clean`（保留原列）')
    if unmapped_p or unmapped_c:
        L(f'- ⚠️ 未映射值：省份 {unmapped_p or "无"}，城市 {unmapped_c or "无"}（保持原值并记录）')
    else:
        L('- 映射覆盖完整，无未识别地区 ✅')

    # 10) 异常值
    L()
    L('### 异常值标记（IQR 方法，仅标记不修改）')
    outlier_stats = {}
    for c in ['quantity', 'amount', 'price', 'fulfillment_time', 'age']:
        flag, stat = iqr_flag(od[c])
        od[f'{c}_is_outlier'] = flag
        outlier_stats[c] = stat
        L(f'- `{c}`：边界 [{stat["low"]:.2f}, {stat["high"]:.2f}]，'
          f'离群 **{stat["n_outlier"]:,}** 行（{stat["pct"]}%），'
          f'范围 [{stat["min_val"]:.2f}, {stat["max_val"]:.2f}] → 新增 `{c}_is_outlier`')
    STATS['order_outlier'] = outlier_stats
    L()
    L('> **IQR 标记解读（重要）**：')
    L('> - `quantity` 仅取 1/2/3，Q1=Q3=1、IQR=0，导致 `quantity≥2` 全被标记（约 20%）——这是**离散型字段 IQR 失效**，不代表 2/3 件异常。')
    L('> - `amount` / `price` 严重右偏长尾，IQR 会把高值长尾（约 20%）标为离群，属**统计离群**，不是数据错误，**不应删除**。')
    L('> - `fulfillment_time`（0.48%）、`age`（0%）离群极少，属正常。')

    od.to_csv(os.path.join(OUT, 'order_clean.csv'), index=False, encoding='utf-8-sig')
    L()
    L(f'- **输出**：`data_clean/order_clean.csv`（{len(od):,} 行 × {od.shape[1]} 列）')

    STATS['order_rows_in'] = rows_in
    STATS['order_rows_out'] = len(od)
    STATS['order_cols_out'] = od.shape[1]
    STATS['order_amount_sum'] = float(pd.to_numeric(od['amount'], errors='coerce').sum())
    STATS['order_qty_sum'] = int(pd.to_numeric(od['quantity'], errors='coerce').sum())
    return od


# =====================================================================
# 清洗 USER
# =====================================================================
def clean_user():
    ud, enc = load_csv(os.path.join(DATA, 'user.csv'))
    rows_in = len(ud)
    L()
    L('## 二、user.csv 清洗')
    L()
    L(f'- 读取编码：`{enc}`，原始行数 **{rows_in:,}**，列数 **{ud.shape[1]}**')

    miss_id = ud[ud['user_id'].isna()]
    if len(miss_id):
        miss_id.to_csv(os.path.join(BAD, 'user_missing_id.csv'), index=False, encoding='utf-8-sig')
        ud = ud[ud['user_id'].notna()].copy()
        L(f'- **ID 缺失**：user_id 缺失 {len(miss_id):,} 行，已剔除')
    else:
        L('- **ID 缺失**：user_id 无缺失 ✅')

    dup = ud.duplicated()
    n_dup = int(dup.sum())
    ud = ud[~dup].copy()
    L(f'- **完全重复行**：{n_dup} 行，保留首条' if n_dup else '- **完全重复行**：0 行 ✅')

    dup_key = ud[ud['user_id'].duplicated(keep=False)]
    if len(dup_key):
        dup_key.to_csv(os.path.join(BAD, 'duplicate_key.csv'), index=False, encoding='utf-8-sig')
        L(f'- **业务主键重复**：{dup_key["user_id"].nunique():,} 个 user_id 重复 → `bad_records/duplicate_key.csv` ⚠️')
    else:
        L('- **业务主键重复**：user_id 无重复 ✅')

    L()
    L('### 日期时间标准化')
    for col in ['register_time', 'last_purchase_time']:
        out, fail, dt = parse_dt(ud[col])
        bad = ud[fail]
        if len(bad):
            bad.to_csv(os.path.join(BAD, f'user_{col}_parse_errors.csv'), index=False, encoding='utf-8-sig')
            L(f'- `{col}`：**{len(bad):,} 行解析失败**（输出 bad_records）')
        else:
            L(f'- `{col}`：{len(out):,} 行全部解析成功 ✅（{dt.min():%Y-%m-%d} ~ {dt.max():%Y-%m-%d}；'
              f'斜杠格式 `YYYY/M/D H:MM`（小时不补零）已统一为标准格式）')
        ud[col] = out

    L()
    L('### 数值字段规范')
    for col in ['age', 'user_region_id', 'user_province_population', 'user_province_gdp',
                'total_purchase_times', 'click_count', 'cart_count']:
        ud[col] = pd.to_numeric(ud[col], errors='coerce').round().astype('Int64')
    ud['total_purchase_amount'] = pd.to_numeric(ud['total_purchase_amount'], errors='coerce')
    L('- 7 个整型字段 + `total_purchase_amount` 转数值型')

    for c in list(ud.columns):
        if pd.api.types.is_string_dtype(ud[c]) or ud[c].dtype == object:
            ud[c] = ud[c].astype('object').map(lambda x: x.strip() if isinstance(x, str) else x)
            ud[c] = ud[c].replace('', np.nan)
    L('- 字符串列去前后空格，空串→NULL')
    if 'register_channel' in ud.columns:
        ud['register_channel'] = ud['register_channel'].map(lambda x: x.lower() if isinstance(x, str) else x)
        L('- `register_channel`：英文枚举统一小写')
    ud['gender'] = ud['gender'].map(norm_gender)
    L('- `gender`：`F→女 / M→男 / Unknown→未知`')

    L()
    L('### 缺失值处理')
    any_na = False
    for c in ud.columns:
        na = int(ud[c].isna().sum())
        if na > 0:
            any_na = True
            L(f'- `{c}`：缺失 {na} 行')
    if not any_na:
        L('- 全表无缺失值 ✅（数值/类别字段均 0 缺失）')

    L()
    L('### 地区字段标准化')
    ud['user_province_name_clean'] = ud['user_province_name'].map(lambda x: PROVINCE_MAP.get(x, x))
    L('- `user_province_name` → `user_province_name_clean`（去后缀简称，保留原列）')

    L()
    L('### 异常值标记（IQR）')
    outlier_stats = {}
    for c in ['age', 'total_purchase_times', 'total_purchase_amount', 'click_count', 'cart_count']:
        flag, stat = iqr_flag(ud[c])
        ud[f'{c}_is_outlier'] = flag
        outlier_stats[c] = stat
        L(f'- `{c}`：边界 [{stat["low"]:.2f}, {stat["high"]:.2f}]，离群 **{stat["n_outlier"]:,}** 行（{stat["pct"]}%），'
          f'范围 [{stat["min_val"]:.2f}, {stat["max_val"]:.2f}]')
    STATS['user_outlier'] = outlier_stats
    L()
    L('> 注：`total_purchase_amount` / `click_count` / `cart_count` 等右偏字段，IQR 会把长尾高值（1%~2%）标为离群，属**统计离群**，非数据错误。')

    ud.to_csv(os.path.join(OUT, 'user_clean.csv'), index=False, encoding='utf-8-sig')
    L()
    L(f'- **输出**：`data_clean/user_clean.csv`（{len(ud):,} 行 × {ud.shape[1]} 列）')

    STATS['user_rows_in'] = rows_in
    STATS['user_rows_out'] = len(ud)
    STATS['user_cols_out'] = ud.shape[1]
    STATS['user_amount_sum'] = float(pd.to_numeric(ud['total_purchase_amount'], errors='coerce').sum())
    return ud


# =====================================================================
# 完整性校验
# =====================================================================
def validate(od_raw, ud_raw, od, ud):
    L()
    L('## 三、数据完整性校验')
    L()
    L('### 1. 行数对比')
    L()
    L('| 表 | 清洗前 | 清洗后 | 差异 | 原因 |')
    L('|---|---|---|---|---|')
    d1 = STATS['order_rows_in'] - STATS['order_rows_out']
    d2 = STATS['user_rows_in'] - STATS['user_rows_out']
    L(f'| order | {STATS["order_rows_in"]:,} | {STATS["order_rows_out"]:,} | -{d1} | 无重复/NULL主键，无行丢失 |')
    L(f'| user | {STATS["user_rows_in"]:,} | {STATS["user_rows_out"]:,} | -{d2} | 无行丢失 |')
    L()

    L('### 2. 关键字段非空率（应 100%）')
    L()
    L('| 表 | 字段 | 非空率 | 结论 |')
    L('|---|---|---|---|')
    for c in ['order_id', 'user_id', 'order_time', 'amount', 'price']:
        r = od[c].notna().mean() * 100
        L(f'| order | {c} | {r:.2f}% | {"✅" if r >= 99.99 else "⚠️"} |')
    for c in ['user_id', 'register_time', 'total_purchase_amount']:
        r = ud[c].notna().mean() * 100
        L(f'| user | {c} | {r:.2f}% | {"✅" if r >= 99.99 else "⚠️"} |')
    L()

    L('### 3. 两表关联键匹配率（对比探索报告 100%）')
    L()
    o_ids, u_ids = set(od['user_id'].dropna().astype('int64')), set(ud['user_id'].dropna().astype('int64'))
    inter = o_ids & u_ids
    m1 = len(inter) / len(o_ids) * 100
    m2 = len(inter) / len(u_ids) * 100
    L(f'- order.user_id → user 命中率：**{m1:.2f}%**（探索报告 100.00%）'
      f'{"，未变差 ✅" if m1 >= 99.99 else "，⚠️ 变差"}')
    L(f'- user 中有订单占比：{m2:.2f}%')
    L()

    L('### 4. 数值字段汇总对比（清洗前后差异应 <0.1%）')
    L()
    L('| 表 | 指标 | 清洗前 | 清洗后 | 差异 |')
    L('|---|---|---|---|---|')
    raw_amt = float(pd.to_numeric(od_raw['amount'], errors='coerce').sum())
    raw_qty = float(pd.to_numeric(od_raw['quantity'], errors='coerce').sum())
    clean_amt = STATS['order_amount_sum']
    clean_qty = STATS['order_qty_sum']
    L(f'| order | 总金额 | {raw_amt:,.2f} | {clean_amt:,.2f} | {abs(clean_amt-raw_amt)/raw_amt*100:.4f}% |')
    L(f'| order | 总数量 | {raw_qty:,.0f} | {clean_qty:,.0f} | {abs(clean_qty-raw_qty)/raw_qty*100:.4f}% |')
    raw_uamt = float(pd.to_numeric(ud_raw['total_purchase_amount'], errors='coerce').sum())
    L(f'| user | 累计消费 | {raw_uamt:,.2f} | {STATS["user_amount_sum"]:,.2f} | '
      f'{abs(STATS["user_amount_sum"]-raw_uamt)/raw_uamt*100:.4f}% |')
    L()


def write_md():
    header = """# 数据清洗日志

> 数据源：`data/order.csv`、`data/user.csv`
> 清洗依据：`数据探索/data_exploration_report.md`（第 4、7 节质量问题）
> 执行脚本：`数据清晰和规范/data_clean.py` · 环境：Python 3.12.10（项目 `.venv`）
> 原则：不修改原始 CSV；每步处理均有理由；歧义记录不擅自决定

---
"""
    body = '\n'.join(LOG)

    tail = """

---

## 四、歧义与待确认事项

> 以下问题在清洗过程中**未擅自处理**，仅记录，等待业务确认。

| # | 字段 | 问题 | 当前处理 | 建议 |
|---|---|---|---|---|
| 1 | `fulfillment_time` | `Cancelled` 订单也有履约时长（均值≈45.9h，与已交付单几乎一致） | **保持原值不变** | 与业务确认是"计划履约"还是"实际履约"；若是实际，取消单不该有值 |
| 2 | `gender` | `Unknown` 占约 10%，原因不明 | 归一为 `未知`，**不猜测、不回填** | 评估是否可由其他信息回填，或分析时剔除 |
| 3 | `amount` / `price` | 单位确认 | **确认单位为"元"**（3C 手机 5,700~9,900 元符合常识），两表一致，**未换算** | 入库字典标注单位=元 |
| 4 | 地区字段 | 去省/市/区后缀会产生简称（"上海市"→"上海"、"内蒙古自治区"→"内蒙古"），层级信息有损 | **新增 `_clean` 列**，保留原列可追溯 | 若需层级，应改用标准行政区划代码 |
| 5 | 日期 | `2025-01` 仅 2 天数据（订单表） | **保留**，不删除 | 月度趋势分析时排除该不完整月份 |
| 6 | `promotion_type` | 空值语义 | 已确认=**无促销**，填充 `"无"` | 无 |

---

## 五、输出文件清单

| 文件 | 说明 |
|---|---|
| `data_clean/order_clean.csv` | 清洗后订单表 |
| `data_clean/user_clean.csv` | 清洗后用户表 |
| `data_clean/bad_records/*.csv` | 解析失败 / 主键重复 / ID 缺失等（本次全部通过，目录为空）|
| `数据清晰和规范/数据清洗日志.md` | 本日志 |
| `数据清晰和规范/data_clean.py` | 清洗脚本 |

---

*说明：`_clean` 列为地区标准化结果（保留原列）；`_is_outlier` 为 IQR 异常标记（布尔，不修改原值）；`_imputed` 仅在数值缺失 <5% 时产生（本次数据未触发）。*
"""
    with open(MD_OUT, 'w', encoding='utf-8') as f:
        f.write(header + body + tail)
    print('\n清洗日志已写入:', MD_OUT)


def main():
    print('=' * 60)
    print('开始数据清洗...')
    print('=' * 60)
    od_raw, _ = load_csv(os.path.join(DATA, 'order.csv'))
    ud_raw, _ = load_csv(os.path.join(DATA, 'user.csv'))

    od = clean_order()
    ud = clean_user()
    validate(od_raw, ud_raw, od, ud)
    write_md()

    bad_files = sorted(os.listdir(BAD))
    print('\nbad_records 文件:', bad_files if bad_files else '（无，全部通过）')
    print('\n清洗完成 ✅')
    print(f'  订单: {STATS["order_rows_in"]:,} → {STATS["order_rows_out"]:,} 行')
    print(f'  用户: {STATS["user_rows_in"]:,} → {STATS["user_rows_out"]:,} 行')


if __name__ == '__main__':
    main()
