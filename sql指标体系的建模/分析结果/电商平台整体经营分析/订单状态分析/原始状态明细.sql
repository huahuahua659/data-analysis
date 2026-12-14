WITH
o AS (
    SELECT `订单状态`, COUNT(*) AS 订单数
    FROM `订单` GROUP BY `订单状态`
),
i AS (
    SELECT o.`订单状态`, SUM(oi.`商品单价`) AS 商品金额, SUM(oi.`运费`) AS 运费
    FROM `订单商品明细` oi
    JOIN `订单` o ON oi.`订单ID` = o.`订单ID`
    GROUP BY o.`订单状态`
),
p AS (
    SELECT o.`订单状态`, SUM(op.`支付金额`) AS 支付金额
    FROM `订单支付` op
    JOIN `订单` o ON op.`订单ID` = o.`订单ID`
    GROUP BY o.`订单状态`
),
base AS (
    SELECT o.`订单状态` AS 状态, o.订单数,
           COALESCE(i.商品金额, 0) + COALESCE(i.运费, 0) AS 商品及运费金额,
           COALESCE(p.支付金额, 0) AS 支付金额
    FROM o
    LEFT JOIN i ON o.`订单状态` = i.`订单状态`
    LEFT JOIN p ON o.`订单状态` = p.`订单状态`
)
SELECT
    CASE 状态
        WHEN 'delivered'   THEN '已交付'
        WHEN 'canceled'    THEN '已取消'
        WHEN 'unavailable' THEN '其他异常（商品不可用）'
        WHEN 'shipped'     THEN '未完成（运输中）'
        WHEN 'invoiced'    THEN '未完成（已开票）'
        WHEN 'processing'  THEN '未完成（处理中）'
        WHEN 'created'     THEN '未完成（已创建）'
        WHEN 'approved'    THEN '未完成（已审核）'
        ELSE '未知'
    END AS 状态分组,
    状态 AS 原始状态值,
    订单数,
    ROUND(订单数 / SUM(订单数) OVER () * 100, 2) AS 订单占比,
    ROUND(商品及运费金额, 2) AS 商品及运费金额,
    ROUND(商品及运费金额 / SUM(商品及运费金额) OVER () * 100, 2) AS 金额占比,
    ROUND(支付金额, 2) AS 支付金额,
    ROUND(支付金额 / NULLIF(订单数, 0), 2) AS 客单价
FROM base
ORDER BY 订单数 DESC;
