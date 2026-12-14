USE olist;

/* ===== 查询 1：提前 / 准时 / 延迟三档 + 准时交付率（主表） ===== */
WITH 有效交付 AS (
    SELECT 订单ID,
           DATEDIFF(客户收货时间, 预计送达日期) AS 偏差天数   -- <0 提前，=0 准时，>0 延迟
    FROM 订单
    WHERE 订单状态 = 'delivered'
      AND 客户收货时间 IS NOT NULL
      AND 预计送达日期 IS NOT NULL
)
SELECT COUNT(*)                                AS 有效交付订单,
       SUM(偏差天数 < 0)                       AS 提前送达,
       SUM(偏差天数 = 0)                       AS 准时送达,
       SUM(偏差天数 > 0)                       AS 延迟送达,
       ROUND(100*SUM(偏差天数 < 0)/COUNT(*),2) AS 提前率,
       ROUND(100*SUM(偏差天数 = 0)/COUNT(*),2) AS 准时率,
       ROUND(100*SUM(偏差天数 > 0)/COUNT(*),2) AS 延迟率,
       ROUND(100*SUM(偏差天数 <= 0)/COUNT(*),2) AS 准时交付率,
       ROUND(AVG(CASE WHEN 偏差天数 < 0 THEN -偏差天数 END),2) AS 平均提前天数,
       ROUND(AVG(CASE WHEN 偏差天数 > 0 THEN  偏差天数 END),2) AS 平均延迟天数
FROM 有效交付;


/* ===== 查询 2：提前 / 延迟的具体幅度（看清"提前"是什么量级） ===== */
WITH 有效交付 AS (
    SELECT DATEDIFF(客户收货时间, 预计送达日期) AS 偏差天数
    FROM 订单
    WHERE 订单状态 = 'delivered'
      AND 客户收货时间 IS NOT NULL AND 预计送达日期 IS NOT NULL
),
分档 AS (
    SELECT CASE WHEN 偏差天数 <= -15 THEN '1.提前15天以上'
                WHEN 偏差天数 <=  -8 THEN '2.提前8-14天'
                WHEN 偏差天数 <=  -3 THEN '3.提前3-7天'
                WHEN 偏差天数 =   -2 THEN '4.提前2天'
                WHEN 偏差天数 =   -1 THEN '5.提前1天'
                WHEN 偏差天数 =    0 THEN '6.准时当天'
                WHEN 偏差天数 =    1 THEN '7.延迟1天'
                WHEN 偏差天数 <=   3 THEN '8.延迟2-3天'
                WHEN 偏差天数 <=   7 THEN '9.延迟4-7天'
                ELSE                      '10.延迟8天以上' END AS 偏差档,
           偏差天数
    FROM 有效交付
)
SELECT 偏差档, COUNT(*) AS 订单数,
       ROUND(100*COUNT(*)/SUM(COUNT(*)) OVER (),2) AS 占比
FROM 分档
GROUP BY 偏差档
ORDER BY 偏差档;


/* ===== 查询 3：月度准时交付率——同时报承诺天数，才能判断指标真假 ===== */
WITH 有效交付 AS (
    SELECT DATE_FORMAT(下单时间,'%Y-%m') AS 月份,
           DATEDIFF(预计送达日期, 下单时间)            AS 承诺天数,
           TIMESTAMPDIFF(HOUR, 下单时间, 客户收货时间)/24 AS 实际天数,
           DATEDIFF(客户收货时间, 预计送达日期)          AS 偏差天数
    FROM 订单
    WHERE 订单状态 = 'delivered'
      AND 客户收货时间 IS NOT NULL AND 预计送达日期 IS NOT NULL
      AND 下单时间 >= '2017-01-01' AND 下单时间 < '2018-09-01'
)
SELECT 月份, COUNT(*) AS 订单数,
       ROUND(AVG(承诺天数),1)                       AS 平均承诺天数,
       ROUND(AVG(实际天数),2)                       AS 平均实际天数,
       ROUND(AVG(承诺天数 - 实际天数),1)            AS 平均缓冲天数,
       ROUND(100*SUM(偏差天数 <= 0)/COUNT(*),2)     AS 准时交付率,
       ROUND(100*SUM(偏差天数 = 0)/COUNT(*),2)      AS 准时率,
       ROUND(100*SUM(偏差天数 > 0)/COUNT(*),2)      AS 延迟率
FROM 有效交付
GROUP BY 月份 ORDER BY 月份;


/* ===== 查询 4：三种考核口径 + 按承诺长度看延迟集中度 ===== */
WITH 有效交付 AS (
    SELECT DATEDIFF(预计送达日期, 下单时间)          AS 承诺天数,
           DATEDIFF(客户收货时间, 预计送达日期)      AS 偏差天数
    FROM 订单
    WHERE 订单状态 = 'delivered'
      AND 客户收货时间 IS NOT NULL AND 预计送达日期 IS NOT NULL
)
SELECT COUNT(*) AS 有效交付,
       ROUND(100*SUM(偏差天数 <= 0)/COUNT(*),2) AS 严格口径_当天及提前,
       ROUND(100*SUM(偏差天数 <= 1)/COUNT(*),2) AS 容忍1天,
       ROUND(100*SUM(偏差天数 <= 3)/COUNT(*),2) AS 容忍3天
FROM 有效交付;

WITH 有效交付 AS (
    SELECT DATEDIFF(预计送达日期, 下单时间) AS 承诺天数,
           DATEDIFF(客户收货时间, 预计送达日期) AS 偏差天数
    FROM 订单
    WHERE 订单状态 = 'delivered'
      AND 客户收货时间 IS NOT NULL AND 预计送达日期 IS NOT NULL
),
分档 AS (
    SELECT CASE WHEN 承诺天数 <= 15 THEN '1.承诺15天以内'
                WHEN 承诺天数 <= 22 THEN '2.承诺16-22天'
                WHEN 承诺天数 <= 30 THEN '3.承诺23-30天'
                ELSE                     '4.承诺30天以上' END AS 承诺档,
           偏差天数
    FROM 有效交付
)
SELECT 承诺档, COUNT(*) AS 订单数,
       ROUND(100*SUM(偏差天数 > 0)/COUNT(*),2) AS 延迟率,
       ROUND(AVG(CASE WHEN 偏差天数 > 0 THEN 偏差天数 END),1) AS 延迟单均延迟天数
FROM 分档 GROUP BY 承诺档 ORDER BY 承诺档;
