WITH
o AS (SELECT `订单状态` AS 状态, COUNT(*) AS 订单数 FROM `订单` GROUP BY `订单状态`),
i AS (SELECT o.`订单状态` AS 状态, SUM(oi.`商品单价`) + SUM(oi.`运费`) AS 商品及运费金额
      FROM `订单商品明细` oi JOIN `订单` o ON oi.`订单ID` = o.`订单ID`
      GROUP BY o.`订单状态`),
p AS (SELECT o.`订单状态` AS 状态, SUM(op.`支付金额`) AS 支付金额
      FROM `订单支付` op JOIN `订单` o ON op.`订单ID` = o.`订单ID`
      GROUP BY o.`订单状态`),
base AS (
    SELECT CASE o.状态
             WHEN 'delivered'   THEN '已交付'
             WHEN 'canceled'    THEN '已取消'
             WHEN 'unavailable' THEN '其他异常（商品不可用）'
             ELSE '未完成（在途）'
           END AS 状态分组,
           o.订单数,
           COALESCE(i.商品及运费金额, 0) AS 金额,
           COALESCE(p.支付金额, 0) AS 支付金额
    FROM o
    LEFT JOIN i ON o.状态 = i.状态
    LEFT JOIN p ON o.状态 = p.状态
)
SELECT 状态分组,
       SUM(订单数) AS 订单数,
       ROUND(SUM(订单数) / SUM(SUM(订单数)) OVER () * 100, 2) AS 订单占比,
       ROUND(SUM(金额), 2) AS 商品及运费金额,
       ROUND(SUM(金额) / SUM(SUM(金额)) OVER () * 100, 2) AS 金额占比,
       ROUND(SUM(支付金额), 2) AS 支付金额
FROM base
GROUP BY 状态分组
ORDER BY 订单数 DESC;
