# -*- coding: utf-8 -*-
"""
图表生成脚本
============
生成报告所需的 8 张图表，保存到本目录下的 charts/。
中文字体自动检测（Microsoft YaHei / SimHei / SimSun）。

运行： <项目>\\.venv\\Scripts\\python.exe make_charts.py
"""
import os
import numpy as np
import pandas as pd
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

plt.rcParams['font.sans-serif'] = ['Microsoft YaHei', 'SimHei', 'SimSun', 'PingFang SC', 'Noto Sans CJK SC']
plt.rcParams['axes.unicode_minus'] = False
plt.rcParams['figure.dpi'] = 110

BASE = os.path.dirname(os.path.abspath(__file__))
DATA_DIR = os.path.join(BASE, '..', 'data')
CHARTS = os.path.join(BASE, 'charts')
os.makedirs(CHARTS, exist_ok=True)

BLUE, ORANGE, GREEN, RED, PURPLE, GRAY = '#4C72B0', '#DD8452', '#55A868', '#C44E52', '#8172B2', '#8C8C8C'

od = pd.read_csv(os.path.join(DATA_DIR, 'order.csv'), encoding='utf-8-sig')
ud = pd.read_csv(os.path.join(DATA_DIR, 'user.csv'), encoding='gbk')
od['order_time_dt'] = pd.to_datetime(od['order_time'])
od['ym'] = od['order_time_dt'].dt.to_period('M').astype(str)
od['calc'] = od['price'] * od['quantity']
od['discount'] = od['amount'] / od['calc']


def save(name):
    plt.savefig(os.path.join(CHARTS, name), bbox_inches='tight')
    plt.close()
    print('已生成 charts/' + name)


# 1. 月度订单趋势
monthly = od.groupby('ym').size()
fig, ax = plt.subplots(figsize=(9, 4.5))
ax.bar(monthly.index, monthly.values, color=BLUE, alpha=0.85)
ax.plot(monthly.index, monthly.values, color=RED, marker='o', linewidth=2, markersize=4)
for i, v in enumerate(monthly.values):
    ax.text(i, v + 800, f'{v:,}', ha='center', va='bottom', fontsize=7, color='#333')
ax.set_title('2024 年订单量月度趋势（爆发式增长）', fontsize=13, fontweight='bold')
ax.set_xlabel('月份'); ax.set_ylabel('订单量（笔）')
ax.grid(axis='y', alpha=0.3, linestyle='--')
ax.set_ylim(0, max(monthly.values) * 1.15)
ax.annotate('1月→12月 增长 42.8 倍', xy=('2024-12', 72464), xytext=('2024-06', 52000),
            fontsize=10, color=RED, fontweight='bold', arrowprops=dict(arrowstyle='->', color=RED))
plt.tight_layout(); save('01_monthly_orders.png')

# 2. 金额分布
fig, axes = plt.subplots(1, 2, figsize=(11, 4))
axes[0].hist(od['amount'], bins=60, color=BLUE, alpha=0.8, edgecolor='white', log=True)
axes[0].axvline(od['amount'].median(), color=RED, linewidth=2, label=f'中位数 ¥{od["amount"].median():.0f}')
axes[0].axvline(od['amount'].mean(), color=ORANGE, linewidth=2, linestyle='--', label=f'均值 ¥{od["amount"].mean():.0f}')
axes[0].set_xscale('log')
axes[0].set_title('订单金额分布（对数刻度，严重右偏）', fontsize=11, fontweight='bold')
axes[0].set_xlabel('订单金额（¥，对数）'); axes[0].set_ylabel('订单数（对数）')
axes[0].legend(fontsize=8); axes[0].grid(alpha=0.3, linestyle='--')
p99 = od['amount'].quantile(0.99)
axes[1].hist(od['amount'][od['amount'] <= p99], bins=50, color=GREEN, alpha=0.8, edgecolor='white')
axes[1].axvline(od['amount'].median(), color=RED, linewidth=2, label='中位数 ¥280')
axes[1].set_title(f'订单金额分布（P99={p99:,.0f} 以内，仍右偏）', fontsize=11, fontweight='bold')
axes[1].set_xlabel('订单金额（¥）'); axes[1].set_ylabel('订单数')
axes[1].legend(fontsize=8); axes[1].grid(alpha=0.3, linestyle='--')
plt.tight_layout(); save('02_amount_distribution.png')

# 3. 类目（双子图）
cat = od.groupby('category').agg(订单数=('order_id', 'count'), 平均客单价=('amount', 'mean')).sort_values('订单数', ascending=False)
x = np.arange(len(cat))
fig, axes = plt.subplots(1, 2, figsize=(12, 4.8))
ax = axes[0]
ax.bar(x, cat['订单数'], color=BLUE, alpha=0.88)
ax.set_ylim(0, max(cat['订单数']) * 1.16)
ax.set_xticks(x); ax.set_xticklabels(cat.index, fontsize=9, rotation=15)
for i, v in enumerate(cat['订单数']):
    ax.text(i, v + 700, f'{v:,}\n({v/len(od)*100:.1f}%)', ha='center', va='bottom', fontsize=8.5, color='#1f3a5f')
ax.set_title('各品类订单量（较均衡）', fontsize=11.5, fontweight='bold'); ax.set_ylabel('订单数（笔）')
ax.grid(axis='y', alpha=0.3, linestyle='--')
ax = axes[1]
ax.bar(x, cat['平均客单价'], color=RED, alpha=0.88)
ax.set_ylim(0, max(cat['平均客单价']) * 1.16)
ax.set_xticks(x); ax.set_xticklabels(cat.index, fontsize=9, rotation=15)
for i, v in enumerate(cat['平均客单价']):
    ax.text(i, v + 60, f'¥{v:,.0f}', ha='center', va='bottom', fontsize=9, color=RED, fontweight='bold')
ax.set_title('各品类平均客单价（3C 电子一枝独秀）', fontsize=11.5, fontweight='bold'); ax.set_ylabel('平均客单价（¥）')
ax.grid(axis='y', alpha=0.3, linestyle='--')
fig.suptitle('五大类目：订单量均衡，客单价差异悬殊', fontsize=13, fontweight='bold', y=1.02)
plt.tight_layout(); save('03_category.png')

# 4. 支付方式
pay = od['payment_method'].value_counts()
fig, ax = plt.subplots(figsize=(6.5, 4.5))
_, _, autotexts = ax.pie(pay.values, labels=pay.index, autopct='%.1f%%',
                         colors=[BLUE, ORANGE, GREEN, PURPLE, GRAY], startangle=90, textprops={'fontsize': 10})
for t in autotexts:
    t.set_color('white'); t.set_fontweight('bold')
ax.set_title('支付方式分布：移动支付占 75%', fontsize=12, fontweight='bold')
plt.tight_layout(); save('04_payment_method.png')

# 5. 促销类型
promo = od.groupby(od['promotion_type'].fillna('无促销')).agg(订单数=('order_id', 'count'), 折扣率=('discount', 'mean'))
promo['折扣率'] *= 100
fig, ax = plt.subplots(figsize=(8, 4.5))
x = np.arange(len(promo))
ax.bar(x, promo['订单数'], color=[GRAY, BLUE, ORANGE, PURPLE], alpha=0.85)
ax.set_xticks(x); ax.set_xticklabels(promo.index, fontsize=10); ax.set_ylabel('订单数（笔）')
for i, (k, row) in enumerate(promo.iterrows()):
    ax.text(i, row['订单数'] + 2000, f'{row["订单数"]:,}\n({row["订单数"]/len(od)*100:.1f}%)', ha='center', fontsize=8, color='#333')
    ax.text(i, row['订单数'] * 0.55, f'{row["折扣率"]:.0f}折' if k != '无促销' else '原价',
            ha='center', fontsize=9, color='white', fontweight='bold')
ax.set_title('促销类型分布：70% 订单无促销，三类促销折扣固定（8/8.5/9 折）', fontsize=11, fontweight='bold')
ax.grid(axis='y', alpha=0.3, linestyle='--')
plt.tight_layout(); save('05_promotion.png')

# 6. 品牌 Top10
brand = od.groupby('brand').size().sort_values(ascending=False).head(10)
fig, ax = plt.subplots(figsize=(8, 4.8))
y = np.arange(len(brand))[::-1]
ax.barh(y, brand.values, color=BLUE, alpha=0.85)
ax.set_yticks(y); ax.set_yticklabels(brand.index, fontsize=10)
for i, v in enumerate(brand.values):
    ax.text(v + 400, y[i], f'{v:,}', va='center', fontsize=8.5)
ax.set_xlabel('订单数（笔）'); ax.set_title('品牌 Top10 销量（15 品牌整体较均衡）', fontsize=12, fontweight='bold')
ax.grid(axis='x', alpha=0.3, linestyle='--')
plt.tight_layout(); save('06_brand_top10.png')

# 7. 消费分层
ud['amt_bin'] = pd.qcut(ud['total_purchase_amount'], 5, labels=['Q1最低', 'Q2', 'Q3', 'Q4', 'Q5最高'])
tier = ud.groupby('amt_bin', observed=False).agg(
    平均消费金额=('total_purchase_amount', 'mean'), 平均购买次数=('total_purchase_times', 'mean'),
    平均点击=('click_count', 'mean'), 平均加购=('cart_count', 'mean'))
fig, ax = plt.subplots(figsize=(9, 4.6))
x = np.arange(len(tier)); w = 0.2
ax.bar(x - 1.5 * w, tier['平均消费金额'], w, color=BLUE, alpha=0.9, label='平均消费金额(¥)')
ax.bar(x - 0.5 * w, tier['平均购买次数'] * 200, w, color=ORANGE, alpha=0.9, label='平均购买次数(×200)')
ax.bar(x + 0.5 * w, tier['平均点击'], w, color=GREEN, alpha=0.9, label='平均点击')
ax.bar(x + 1.5 * w, tier['平均加购'], w, color=PURPLE, alpha=0.9, label='平均加购')
ax.set_xticks(x); ax.set_xticklabels(tier.index, fontsize=10)
ax.set_title('用户消费分层：消费、次数、活跃度同向递增', fontsize=11, fontweight='bold')
ax.legend(fontsize=8, loc='upper left'); ax.grid(axis='y', alpha=0.3, linestyle='--')
plt.tight_layout(); save('07_consumption_tiers.png')

# 8. 相关性热力图
cols = ['total_purchase_times', 'total_purchase_amount', 'click_count', 'cart_count']
corr = ud[cols].corr()
labels = ['购买次数', '消费金额', '点击次数', '加购次数']
fig, ax = plt.subplots(figsize=(6, 5))
im = ax.imshow(corr.values, cmap='RdYlBu_r', vmin=0.3, vmax=0.75)
ax.set_xticks(range(len(labels))); ax.set_xticklabels(labels, fontsize=10)
ax.set_yticks(range(len(labels))); ax.set_yticklabels(labels, fontsize=10)
for i in range(len(labels)):
    for j in range(len(labels)):
        ax.text(j, i, f'{corr.values[i, j]:.2f}', ha='center', va='center',
                fontsize=11, color='white' if corr.values[i, j] > 0.52 else '#333', fontweight='bold')
ax.set_title('用户行为指标相关性（相关≠因果）', fontsize=12, fontweight='bold')
plt.colorbar(im, ax=ax, shrink=0.85)
plt.tight_layout(); save('08_correlation.png')

print('\n全部图表已生成到:', CHARTS)
