# -*- coding: utf-8 -*-
"""
数据探索分析脚本
================
读取 data/ 下的 order.csv 与 user.csv，完成：
  1. 数据读取（自动探测编码：UTF-8-SIG / UTF-8 / GBK / GB18030）
  2. 数据理解（行列数、字段、dtype、前后5行、缺失、重复）
  3. 数据质量（伪缺失、空格、异常值分位数）
  4. 字段分析（数值 / 类别 / 日期 / 相关性）
  5. 关联分析（user_id 匹配率 + 跨表发现）

运行： <项目>\\.venv\\Scripts\\python.exe explore.py
不修改任何原始文件。
"""
import os
import pandas as pd
import numpy as np

pd.set_option('display.max_columns', None)
pd.set_option('display.width', 250)
pd.set_option('display.max_colwidth', 20)

BASE = os.path.dirname(os.path.abspath(__file__))   # .../数据分析/数据探索
DATA_DIR = os.path.join(BASE, '..', 'data')         # .../数据分析/data
ORDER_CSV = os.path.join(DATA_DIR, 'order.csv')
USER_CSV = os.path.join(DATA_DIR, 'user.csv')

ENCODINGS = ['utf-8-sig', 'utf-8', 'gbk', 'gb18030']


def load_csv(path):
    """依次尝试多种编码，自动探测分隔符，返回 (df, encoding)。"""
    last_err = None
    for enc in ENCODINGS:
        try:
            df = pd.read_csv(path, encoding=enc, sep=None, engine='python')
            return df, enc
        except Exception as e:
            last_err = e
    raise last_err


def overview(df, name):
    print('\n' + '=' * 70)
    print(f'【{name}】 行数={df.shape[0]:,}  列数={df.shape[1]}')
    print('字段:', list(df.columns))
    print('缺失率(%) >0 的字段:')
    miss = (df.isna().mean() * 100).round(2)
    print(miss[miss > 0].to_string() if (miss > 0).any() else '  无')
    print('完全重复行数:', df.duplicated().sum())
    for k in ['order_id', 'user_id']:
        if k in df.columns:
            print(f'{k}: 唯一值={df[k].nunique():,} 重复={df[k].duplicated().sum():,}')
    print('前5行:'); print(df.head(5).to_string())
    print('后5行:'); print(df.tail(5).to_string())


def quality_checks(od, ud):
    print('\n' + '=' * 70)
    print('【数据质量】')
    # 伪缺失
    if 'gender' in od.columns:
        print('order.gender 取值:', od['gender'].value_counts(dropna=False).to_dict())
        print('user.gender  取值:', ud['gender'].value_counts(dropna=False).to_dict())
    # promotion_type 空值是否等于无折扣
    if 'promotion_type' in od.columns:
        calc = od['price'] * od['quantity']
        no_disc = np.isclose(od['amount'], calc)
        print(f'promotion_type 空值 {od["promotion_type"].isna().sum():,} 行；'
              f'amount==price*quantity(无折扣) {no_disc.sum():,} 行 -> 两者一致说明空值=无促销')
    # 前后空格 / 空串
    for df, nm in [(od, 'order'), (ud, 'user')]:
        for c in df.columns:
            if pd.api.types.is_string_dtype(df[c]):
                s = df[c].astype(str)
                lead, trail = s.str.match(r'^\s').sum(), s.str.match(r'.*\s$').sum()
                empty = (s.str.strip() == '').sum()
                if lead or trail or empty:
                    print(f'{nm}.{c}: 前导空格={lead} 尾随空格={trail} 空串={empty}')
    # 数值字段分位数
    print('\n核心数值字段分位数 P1/P25/P50/P75/P99/max:')
    for c in ['quantity', 'amount', 'price', 'age', 'fulfillment_time']:
        if c in od.columns:
            q = [round(float(od[c].quantile(p)), 2) for p in [0.01, 0.25, 0.5, 0.75, 0.99, 1.0]]
            print(f'  order.{c}: {q}')
    for c in ['total_purchase_times', 'total_purchase_amount', 'click_count', 'cart_count']:
        if c in ud.columns:
            q = [round(float(ud[c].quantile(p)), 2) for p in [0.01, 0.25, 0.5, 0.75, 0.99, 1.0]]
            print(f'  user.{c}: {q}')
    # 冗余字段一致性
    m = od.merge(ud[['user_id', 'gender', 'age']], on='user_id', suffixes=('_o', '_u'))
    print('\n冗余字段一致性: gender 不一致=', (m['gender_o'] != m['gender_u']).sum(),
          ' age 不一致=', (m['age_o'] != m['age_u']).sum(), f' (总 {len(m):,})')


def field_analysis(od, ud):
    print('\n' + '=' * 70)
    print('【字段分析 - 类别 Top10】')
    for c in ['payment_method', 'order_status', 'category', 'brand', 'shipping_city', 'gender']:
        if c in od.columns:
            vc = od[c].value_counts(dropna=False).head(10)
            print(f'\norder.{c} (唯一值 {od[c].nunique()}):')
            print('\n'.join([f'   {k}: {v:,} ({v/len(od)*100:.1f}%)' for k, v in vc.items()]))

    print('\n【字段分析 - 日期趋势】')
    od['order_time_dt'] = pd.to_datetime(od['order_time'], errors='coerce')
    od['ym'] = od['order_time_dt'].dt.to_period('M')
    print('下单时间范围:', od['order_time_dt'].min(), '~', od['order_time_dt'].max())
    print('按月订单量:')
    print(od.groupby('ym').size().to_string())

    print('\n【字段分析 - 相关性】')
    merged = od.merge(ud[['user_id', 'total_purchase_times', 'total_purchase_amount', 'click_count', 'cart_count']],
                      on='user_id', how='left')
    cols = ['amount', 'price', 'quantity', 'total_purchase_times', 'total_purchase_amount', 'click_count', 'cart_count']
    print(merged[cols].corr().round(2).to_string())


def relation_analysis(od, ud):
    print('\n' + '=' * 70)
    print('【关联分析 user_id】')
    o_ids, u_ids = set(od['user_id'].unique()), set(ud['user_id'].unique())
    inter = o_ids & u_ids
    print(f'order 用户 {len(o_ids):,}；user 用户 {len(u_ids):,}')
    print(f'order->user 命中率: {len(inter)/len(o_ids)*100:.2f}%')
    print(f'user 有订单占比 : {len(inter)/len(u_ids)*100:.2f}%')
    print(f'仅 user 表(无订单)用户: {len(u_ids - o_ids):,}')

    print('\n无订单 vs 有订单 行为对比:')
    ud['has_order'] = ud['user_id'].isin(o_ids)
    print(ud.groupby('has_order')[['click_count', 'cart_count', 'total_purchase_times', 'total_purchase_amount']]
          .mean().round(2).to_string())


def main():
    print('读取订单表...')
    od, oe = load_csv(ORDER_CSV)
    print('order 编码:', oe)
    print('读取用户表...')
    ud, ue = load_csv(USER_CSV)
    print('user 编码:', ue)

    overview(od, 'order.csv')
    overview(ud, 'user.csv')
    quality_checks(od, ud)
    field_analysis(od, ud)
    relation_analysis(od, ud)
    print('\n数据分析完成。')


if __name__ == '__main__':
    main()
