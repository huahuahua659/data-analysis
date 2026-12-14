WITH
o AS (
    SELECT COUNT(*) AS 总单数,
           SUM(CASE WHEN `订单状态` = 'delivered' THEN 1 ELSE 0 END) AS 交付单数
    FROM `订单`
),
i AS (
    SELECT SUM(oi.`商品单价`) AS 商品金额,
           SUM(oi.`运费`)     AS 运费,
           COUNT(*)           AS 明细行,
           SUM(CASE WHEN o.`订单状态` = 'delivered' THEN oi.`商品单价` ELSE 0 END) AS 交付商品金额,
           SUM(CASE WHEN o.`订单状态` = 'delivered' THEN oi.`运费`     ELSE 0 END) AS 交付运费,
           SUM(CASE WHEN o.`订单状态` = 'delivered' THEN 1 ELSE 0 END)             AS 交付明细行
    FROM `订单商品明细` oi
    JOIN `订单` o ON oi.`订单ID` = o.`订单ID`
),
p AS (
    SELECT SUM(op.`支付金额`) AS 支付金额,
           SUM(CASE WHEN o.`订单状态` = 'delivered' THEN op.`支付金额` ELSE 0 END) AS 交付支付金额
    FROM `订单支付` op
    JOIN `订单` o ON op.`订单ID` = o.`订单ID`
),
cu AS (
    SELECT COUNT(DISTINCT c.`客户唯一ID`) AS 客户数,
           COUNT(DISTINCT CASE WHEN o.`订单状态` = 'delivered'
                               THEN c.`客户唯一ID` END) AS 交付客户数
    FROM `客户` c
    JOIN `订单` o ON c.`客户ID` = o.`客户ID`
)
SELECT '总订单数' AS 指标, o.总单数 AS 全量口径, o.交付单数 AS 已交付口径, '笔' AS 单位 FROM o
UNION ALL SELECT '完成订单数（已交付）', o.交付单数, o.交付单数, '笔' FROM o
UNION ALL SELECT '商品交易金额', i.商品金额, i.交付商品金额, '元' FROM i
UNION ALL SELECT '运费总额', i.运费, i.交付运费, '元' FROM i
UNION ALL SELECT '商品金额＋运费', i.商品金额 + i.运费, i.交付商品金额 + i.交付运费, '元' FROM i
UNION ALL SELECT '支付总金额', p.支付金额, p.交付支付金额, '元' FROM p
UNION ALL SELECT '平均订单金额（客单价）',
    ROUND(p.支付金额 / NULLIF(o.总单数, 0), 2),
    ROUND(p.交付支付金额 / NULLIF(o.交付单数, 0), 2), '元' FROM o, p
UNION ALL SELECT '平均每单商品明细行数',
    ROUND(i.明细行 / NULLIF(o.总单数, 0), 2),
    ROUND(i.交付明细行 / NULLIF(o.交付单数, 0), 2), '行' FROM o, i
UNION ALL SELECT '客户总数', cu.客户数, cu.交付客户数, '人' FROM cu;
