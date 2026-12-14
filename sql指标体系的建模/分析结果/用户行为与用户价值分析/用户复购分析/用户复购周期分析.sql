WITH base AS (
    SELECT c.`客户唯一ID` AS uid, o.`订单ID`, o.`下单时间`
    FROM `订单` o
    JOIN `客户` c ON o.`客户ID` = c.`客户ID`
    WHERE o.`订单状态` = 'delivered'
),
seq AS (
    SELECT uid, 下单时间,
           ROW_NUMBER() OVER (PARTITION BY uid ORDER BY 下单时间, 订单ID) AS rn
    FROM base
),
u AS (
    SELECT uid, MAX(rn) AS 单数,
           MIN(CASE WHEN rn = 1 THEN 下单时间 END) AS 首购时间,
           MIN(CASE WHEN rn = 2 THEN 下单时间 END) AS 二购时间
    FROM seq GROUP BY uid
),
obs AS (SELECT MAX(下单时间) AS 截止时间 FROM base),
calc AS (
    SELECT u.uid, u.单数, u.首购时间,
           DATEDIFF(u.二购时间, u.首购时间) AS 二购间隔,
           DATEDIFF(o.截止时间, u.首购时间)  AS 观察天数
    FROM u CROSS JOIN obs o
)
SELECT '30天内' AS 首次购买后时间,
       SUM(CASE WHEN 二购间隔 <= 30 THEN 1 ELSE 0 END) AS 复购用户数,
       ROUND(SUM(CASE WHEN 二购间隔 <= 30 THEN 1 ELSE 0 END) / COUNT(*) * 100, 2) AS 占全部用户比,
       SUM(CASE WHEN 观察天数 >= 30 THEN 1 ELSE 0 END) AS 观察满期用户数,
       ROUND(SUM(CASE WHEN 二购间隔 <= 30 THEN 1 ELSE 0 END)
             / NULLIF(SUM(CASE WHEN 观察天数 >= 30 THEN 1 ELSE 0 END), 0) * 100, 2) AS 满期口径复购率
FROM calc
UNION ALL SELECT '60天内',
       SUM(CASE WHEN 二购间隔 <= 60 THEN 1 ELSE 0 END),
       ROUND(SUM(CASE WHEN 二购间隔 <= 60 THEN 1 ELSE 0 END) / COUNT(*) * 100, 2),
       SUM(CASE WHEN 观察天数 >= 60 THEN 1 ELSE 0 END),
       ROUND(SUM(CASE WHEN 二购间隔 <= 60 THEN 1 ELSE 0 END)
             / NULLIF(SUM(CASE WHEN 观察天数 >= 60 THEN 1 ELSE 0 END), 0) * 100, 2)
FROM calc
UNION ALL SELECT '90天内',
       SUM(CASE WHEN 二购间隔 <= 90 THEN 1 ELSE 0 END),
       ROUND(SUM(CASE WHEN 二购间隔 <= 90 THEN 1 ELSE 0 END) / COUNT(*) * 100, 2),
       SUM(CASE WHEN 观察天数 >= 90 THEN 1 ELSE 0 END),
       ROUND(SUM(CASE WHEN 二购间隔 <= 90 THEN 1 ELSE 0 END)
             / NULLIF(SUM(CASE WHEN 观察天数 >= 90 THEN 1 ELSE 0 END), 0) * 100, 2)
FROM calc
UNION ALL SELECT '180天内',
       SUM(CASE WHEN 二购间隔 <= 180 THEN 1 ELSE 0 END),
       ROUND(SUM(CASE WHEN 二购间隔 <= 180 THEN 1 ELSE 0 END) / COUNT(*) * 100, 2),
       SUM(CASE WHEN 观察天数 >= 180 THEN 1 ELSE 0 END),
       ROUND(SUM(CASE WHEN 二购间隔 <= 180 THEN 1 ELSE 0 END)
             / NULLIF(SUM(CASE WHEN 观察天数 >= 180 THEN 1 ELSE 0 END), 0) * 100, 2)
FROM calc;
