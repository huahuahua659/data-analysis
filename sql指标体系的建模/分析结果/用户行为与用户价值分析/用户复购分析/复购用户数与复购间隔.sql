WITH base AS (
    SELECT c.`客户唯一ID` AS uid, o.`订单ID`, o.`下单时间`
    FROM `订单` o
    JOIN `客户` c ON o.`客户ID` = c.`客户ID`
    WHERE o.`订单状态` = 'delivered'
),
seq AS (
    SELECT uid, 订单ID, 下单时间,
           ROW_NUMBER() OVER (PARTITION BY uid ORDER BY 下单时间, 订单ID) AS rn
    FROM base
),
u AS (
    SELECT uid,
           MAX(rn) AS 单数,
           MIN(CASE WHEN rn = 1 THEN 下单时间 END) AS 首购时间,
           MIN(CASE WHEN rn = 2 THEN 下单时间 END) AS 二购时间
    FROM seq GROUP BY uid
),
gap2 AS (
    SELECT uid, DATEDIFF(二购时间, 首购时间) AS d2
    FROM u WHERE 二购时间 IS NOT NULL
),
gapall AS (
    SELECT uid,
           DATEDIFF(下单时间, LAG(下单时间) OVER (PARTITION BY uid ORDER BY 下单时间, 订单ID)) AS 间隔
    FROM seq
),
m AS (
    SELECT (SELECT COUNT(*) FROM u) AS 用户数,
           (SELECT COUNT(*) FROM u WHERE 单数 = 1)  AS 单次,
           (SELECT COUNT(*) FROM u WHERE 单数 >= 2) AS 多次,
           (SELECT ROUND(AVG(间隔), 1) FROM gapall WHERE 间隔 IS NOT NULL) AS 全间隔均值,
           (SELECT ROUND(AVG(d2), 1) FROM gap2) AS 二购均值,
           (SELECT ROUND(AVG(d2), 1) FROM gap2 WHERE d2 <= 365) AS 二购均值截尾,
           (SELECT AVG(d2)
            FROM (SELECT d2, ROW_NUMBER() OVER (ORDER BY d2) i, COUNT(*) OVER () n FROM gap2) t
            WHERE i IN (FLOOR((n+1)/2), CEIL((n+1)/2))) AS 二购中位数
)
SELECT '总用户数（已交付口径）' 指标, 用户数 数值, '人' 单位 FROM m
UNION ALL SELECT '只购买一次的用户数', 单次, '人' FROM m
UNION ALL SELECT '购买两次及以上的用户数', 多次, '人' FROM m
UNION ALL SELECT '复购率', ROUND(多次 / NULLIF(用户数, 0) * 100, 2), '%' FROM m
UNION ALL SELECT '平均复购间隔（所有相邻订单间隔）', 全间隔均值, '天' FROM m
UNION ALL SELECT '第二次购买距首次（均值）', 二购均值, '天' FROM m
UNION ALL SELECT '第二次购买距首次（中位数）', ROUND(二购中位数, 1), '天' FROM m
UNION ALL SELECT '第二次购买距首次（剔除 >365 天后均值）', 二购均值截尾, '天' FROM m;
