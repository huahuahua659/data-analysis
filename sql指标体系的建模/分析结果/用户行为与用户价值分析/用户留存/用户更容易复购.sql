WITH ord AS (
    SELECT c.`客户唯一ID` AS uid, o.`订单ID`, oi.`商品单价`
    FROM `订单` o
    JOIN `客户` c ON o.`客户ID` = c.`客户ID`
    JOIN `订单商品明细` oi ON o.`订单ID` = oi.`订单ID`
    WHERE o.`订单状态` = 'delivered'
),
u AS (
    SELECT uid, COUNT(DISTINCT 订单ID) AS 单数, SUM(商品单价) AS 金额
    FROM ord GROUP BY uid
)
SELECT CASE WHEN 金额 < 60  THEN 'A: 60元以下'
            WHEN 金额 < 120 THEN 'B: 60-120元'
            WHEN 金额 < 200 THEN 'C: 120-200元'
            WHEN 金额 < 400 THEN 'D: 200-400元'
            ELSE 'E: 400元以上' END AS 首单金额档,
       COUNT(*) AS 用户数,
       ROUND(COUNT(*) / SUM(COUNT(*)) OVER () * 100, 2) AS 用户占比,
       SUM(CASE WHEN 单数 >= 2 THEN 1 ELSE 0 END) AS 复购用户,
       ROUND(SUM(CASE WHEN 单数 >= 2 THEN 1 ELSE 0 END) / COUNT(*) * 100, 2) AS 复购率,
       ROUND(AVG(金额), 2) AS 人均累计金额
FROM u
GROUP BY 首单金额档
ORDER BY 首单金额档;
