WITH
o AS (
    SELECT DATE_FORMAT(`下单时间`, '%Y-%m') AS 月份,
           COUNT(*) AS 订单数,
           SUM(CASE WHEN `订单状态` = 'delivered' THEN 1 ELSE 0 END) AS 交付订单数
    FROM `订单`
    GROUP BY DATE_FORMAT(`下单时间`, '%Y-%m')
),
i AS (
    SELECT DATE_FORMAT(o.`下单时间`, '%Y-%m') AS 月份,
           SUM(oi.`商品单价`) AS 商品金额,
           SUM(oi.`运费`)     AS 运费
    FROM `订单商品明细` oi
    JOIN `订单` o ON oi.`订单ID` = o.`订单ID`
    GROUP BY DATE_FORMAT(o.`下单时间`, '%Y-%m')
),
p AS (
    SELECT DATE_FORMAT(o.`下单时间`, '%Y-%m') AS 月份,
           SUM(op.`支付金额`) AS 支付金额
    FROM `订单支付` op
    JOIN `订单` o ON op.`订单ID` = o.`订单ID`
    GROUP BY DATE_FORMAT(o.`下单时间`, '%Y-%m')
),
cu AS (
    SELECT DATE_FORMAT(o.`下单时间`, '%Y-%m') AS 月份,
           COUNT(DISTINCT c.`客户唯一ID`) AS 客户数
    FROM `订单` o
    JOIN `客户` c ON o.`客户ID` = c.`客户ID`
    GROUP BY DATE_FORMAT(o.`下单时间`, '%Y-%m')
),
m AS (
    SELECT o.月份, o.订单数, o.交付订单数,
           i.商品金额, i.运费, p.支付金额, cu.客户数,
           ROUND(p.支付金额 / NULLIF(o.订单数, 0), 2) AS 客单价
    FROM o
    LEFT JOIN i  ON o.月份 = i.月份
    LEFT JOIN p  ON o.月份 = p.月份
    LEFT JOIN cu ON o.月份 = cu.月份
)
SELECT 月份, 订单数, 交付订单数, 商品金额, 运费, 支付金额, 客单价, 客户数,
       ROUND((订单数 - LAG(订单数) OVER (ORDER BY 月份))
             / NULLIF(LAG(订单数) OVER (ORDER BY 月份), 0) * 100, 2) AS 订单环比增长率,
       ROUND((支付金额 - LAG(支付金额) OVER (ORDER BY 月份))
             / NULLIF(LAG(支付金额) OVER (ORDER BY 月份), 0) * 100, 2) AS 支付金额环比增长率
FROM m
ORDER BY 月份;
