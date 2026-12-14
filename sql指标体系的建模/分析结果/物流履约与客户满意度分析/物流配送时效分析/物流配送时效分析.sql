USE olist;

/* ===== 查询 1：三段时长总览（均值 / 中位数 / 极值） ===== */
WITH d AS (
    SELECT TIMESTAMPDIFF(HOUR, 下单时间, 交付承运商时间)/24 AS 下单到交运,
           TIMESTAMPDIFF(HOUR, 交付承运商时间, 客户收货时间)/24 AS 交运到收货,
           TIMESTAMPDIFF(HOUR, 下单时间, 客户收货时间)/24 AS 总时长
    FROM 订单
    WHERE 订单状态 = 'delivered'
      AND 客户收货时间 IS NOT NULL AND 交付承运商时间 IS NOT NULL
      AND 客户收货时间 >= 交付承运商时间      -- 剔除时间倒挂
),
w AS (
    SELECT 下单到交运 a1, 交运到收货 a2, 总时长 a3,
           ROW_NUMBER() OVER (ORDER BY 下单到交运)        r1, COUNT(*) OVER () n1,
           ROW_NUMBER() OVER (ORDER BY 交运到收货)        r2, COUNT(*) OVER () n2,
           ROW_NUMBER() OVER (ORDER BY 总时长)            r3, COUNT(*) OVER () n3
    FROM d
)
SELECT COUNT(*) AS 样本,
       ROUND(AVG(a1),2) AS 下单到交运_均值,
       ROUND(AVG(CASE WHEN r1 IN ((n1+1) DIV 2, (n1+2) DIV 2) THEN a1 END),2) AS 下单到交运_中位,
       ROUND(AVG(a2),2) AS 交运到收货_均值,
       ROUND(AVG(CASE WHEN r2 IN ((n2+1) DIV 2, (n2+2) DIV 2) THEN a2 END),2) AS 交运到收货_中位,
       ROUND(AVG(a3),2) AS 总时长_均值,
       ROUND(AVG(CASE WHEN r3 IN ((n3+1) DIV 2, (n3+2) DIV 2) THEN a3 END),2) AS 总时长_中位,
       ROUND(MAX(a3),1) AS 最长天数
FROM w;


/* ===== 查询 2：按月平均配送时长 ===== */
WITH d AS (
    SELECT DATE_FORMAT(下单时间, '%Y-%m') AS 月份,
           TIMESTAMPDIFF(HOUR, 下单时间, 交付承运商时间)/24 AS 下单到交运,
           TIMESTAMPDIFF(HOUR, 交付承运商时间, 客户收货时间)/24 AS 交运到收货,
           TIMESTAMPDIFF(HOUR, 下单时间, 客户收货时间)/24 AS 总时长,
           DATEDIFF(客户收货时间, 预计送达日期) AS 超期天数
    FROM 订单
    WHERE 订单状态 = 'delivered'
      AND 客户收货时间 IS NOT NULL AND 交付承运商时间 IS NOT NULL
      AND 客户收货时间 >= 交付承运商时间
      AND 下单时间 >= '2017-01-01' AND 下单时间 < '2018-09-01'   -- 剔除残缺月份
)
SELECT 月份, COUNT(*) AS 订单数,
       ROUND(AVG(下单到交运),2) AS 下单到交运,
       ROUND(AVG(交运到收货),2) AS 交运到收货,
       ROUND(AVG(总时长),2)     AS 总时长,
       ROUND(100*SUM(超期天数>0)/COUNT(*),2) AS 超期率,
       ROUND(AVG(CASE WHEN 超期天数>0 THEN 超期天数 END),1) AS 超期单平均超期天数
FROM d
GROUP BY 月份 ORDER BY 月份;


/* ===== 查询 3：总时长分档分布 ===== */
WITH d AS (
    SELECT TIMESTAMPDIFF(HOUR, 下单时间, 客户收货时间)/24 AS 总时长
    FROM 订单
    WHERE 订单状态 = 'delivered'
      AND 客户收货时间 IS NOT NULL AND 交付承运商时间 IS NOT NULL
      AND 客户收货时间 >= 交付承运商时间
)
SELECT CASE WHEN 总时长 <= 3  THEN '1.3天以内'
            WHEN 总时长 <= 7  THEN '2.4-7天'
            WHEN 总时长 <= 15 THEN '3.8-15天'
            WHEN 总时长 <= 30 THEN '4.16-30天'
            ELSE '5.30天以上' END AS 时长档,
       COUNT(*) AS 订单数,
       ROUND(100*COUNT(*)/SUM(COUNT(*)) OVER (),2) AS 占比,
       ROUND(AVG(总时长),2) AS 档内均值
FROM d
GROUP BY 时长档 ORDER BY 时长档;


/* ===== 查询 4：超期情况总览 ===== */
SELECT COUNT(*) AS 已交付订单,
       SUM(DATEDIFF(客户收货时间, 预计送达日期) > 0) AS 超期单,
       ROUND(100*SUM(DATEDIFF(客户收货时间, 预计送达日期) > 0)/COUNT(*),2) AS 超期率,
       ROUND(AVG(CASE WHEN DATEDIFF(客户收货时间, 预计送达日期) > 0
                      THEN DATEDIFF(客户收货时间, 预计送达日期) END),1) AS 超期单平均超期天数
FROM 订单
WHERE 订单状态 = 'delivered' AND 客户收货时间 IS NOT NULL AND 预计送达日期 IS NOT NULL;
