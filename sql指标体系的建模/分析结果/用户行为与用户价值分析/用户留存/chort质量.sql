WITH ord AS (
    SELECT c.`客户唯一ID` AS uid, o.`订单ID`, o.`下单时间`, oi.`商品单价`
    FROM `订单` o
    JOIN `客户` c ON o.`客户ID` = c.`客户ID`
    JOIN `订单商品明细` oi ON o.`订单ID` = oi.`订单ID`
    WHERE o.`订单状态` = 'delivered'
),
u AS (
    SELECT uid, MIN(下单时间) AS 首购, MAX(下单时间) AS 末购,
           COUNT(DISTINCT 订单ID) AS 单数, SUM(商品单价) AS 金额
    FROM ord GROUP BY uid
)
SELECT DATE_FORMAT(首购, '%Y-%m') AS 首购月份,
       COUNT(*) AS 首购用户,
       ROUND(AVG(金额), 2) AS 人均累计金额,
       ROUND(AVG(DATEDIFF(末购, 首购)), 0) AS 平均活跃跨度天,
       SUM(CASE WHEN DATEDIFF(末购, 首购) >= 180 AND 单数 >= 2 THEN 1 ELSE 0 END) AS 半年后仍活跃,
       ROUND(SUM(CASE WHEN DATEDIFF(末购, 首购) >= 180 AND 单数 >= 2 THEN 1 ELSE 0 END)
             / COUNT(*) * 100, 2) AS 长期购买比例
FROM u
WHERE DATE_FORMAT(首购, '%Y-%m') BETWEEN '2017-01' AND '2018-02'
GROUP BY DATE_FORMAT(首购, '%Y-%m')
ORDER BY 首购月份;
