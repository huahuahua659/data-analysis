WITH
o AS (
    SELECT c.`客户唯一ID` AS uid,
           COUNT(DISTINCT o.`订单ID`) AS 单数,
           COUNT(DISTINCT CASE WHEN o.`订单状态` = 'delivered'
                               THEN o.`订单ID` END) AS 交付单数
    FROM `订单` o
    JOIN `客户` c ON o.`客户ID` = c.`客户ID`
    GROUP BY c.`客户唯一ID`
),
p AS (
    SELECT c.`客户唯一ID` AS uid,
           SUM(op.`支付金额`) AS 支付额,
           SUM(CASE WHEN o.`订单状态` = 'delivered' THEN op.`支付金额` ELSE 0 END) AS 交付支付额
    FROM `订单支付` op
    JOIN `订单` o ON op.`订单ID` = o.`订单ID`
    JOIN `客户` c ON o.`客户ID` = c.`客户ID`
    GROUP BY c.`客户唯一ID`
),
u AS (
    SELECT o.uid, o.单数, o.交付单数,
           COALESCE(p.支付额, 0)     AS 支付额,
           COALESCE(p.交付支付额, 0) AS 交付支付额
    FROM o
    LEFT JOIN p ON o.uid = p.uid
),
s AS (
    SELECT COUNT(*) AS 用户数,
           SUM(单数) AS 总单数,
           SUM(CASE WHEN 单数 = 1  THEN 1 ELSE 0 END) AS 单次用户,
           SUM(CASE WHEN 单数 >= 2 THEN 1 ELSE 0 END) AS 复购用户,
           SUM(支付额) AS 支付总额,
           SUM(CASE WHEN 交付单数 > 0  THEN 1 ELSE 0 END) AS 交付用户数,
           SUM(交付单数) AS 交付单数合计,
           SUM(CASE WHEN 交付单数 = 1  THEN 1 ELSE 0 END) AS 交付单次用户,
           SUM(CASE WHEN 交付单数 >= 2 THEN 1 ELSE 0 END) AS 交付复购用户,
           SUM(交付支付额) AS 交付支付总额
    FROM u
)
SELECT '总用户数' AS 指标, 用户数 AS 全量口径, 交付用户数 AS 已交付口径, '人' AS 单位 FROM s
UNION ALL SELECT '总订单数（订单表口径）', 总单数, 交付单数合计, '笔' FROM s
UNION ALL SELECT '人均购买订单数',
    ROUND(总单数 / NULLIF(用户数, 0), 3),
    ROUND(交付单数合计 / NULLIF(交付用户数, 0), 3), '笔/人' FROM s
UNION ALL SELECT '首次购买用户数（仅 1 单）', 单次用户, 交付单次用户, '人' FROM s
UNION ALL SELECT '多次购买用户数（≥2 单）', 复购用户, 交付复购用户, '人' FROM s
UNION ALL SELECT '用户复购率',
    ROUND(复购用户 / NULLIF(用户数, 0) * 100, 2),
    ROUND(交付复购用户 / NULLIF(交付用户数, 0) * 100, 2), '%' FROM s
UNION ALL SELECT '用户平均消费金额（ARPU）',
    ROUND(支付总额 / NULLIF(用户数, 0), 2),
    ROUND(交付支付总额 / NULLIF(交付用户数, 0), 2), '元/人' FROM s
UNION ALL SELECT '复购用户贡献订单占比',
    ROUND((总单数 - 单次用户) / NULLIF(总单数, 0) * 100, 2),
    ROUND((交付单数合计 - 交付单次用户) / NULLIF(交付单数合计, 0) * 100, 2), '%' FROM s;
