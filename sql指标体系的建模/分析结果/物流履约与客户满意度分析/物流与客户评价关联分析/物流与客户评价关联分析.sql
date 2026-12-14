USE olist;

/* ===== 查询 1：交付情况 × 评价（用户框架表，5 档） ===== */
WITH 交付 AS (
    SELECT 订单ID, DATEDIFF(客户收货时间, 预计送达日期) AS 偏差
    FROM 订单
    WHERE 订单状态 = 'delivered'
      AND 客户收货时间 IS NOT NULL AND 预计送达日期 IS NOT NULL
),
评价 AS (                                   -- 一单多评价先聚合，防止放大
    SELECT 订单ID, AVG(评价分数) AS 分数 FROM 订单评价 GROUP BY 订单ID
),
配 AS (SELECT d.偏差, e.分数 FROM 交付 d JOIN 评价 e ON e.订单ID = d.订单ID),
分档 AS (
    SELECT CASE WHEN 偏差 < 0  THEN '1.提前送达'
                WHEN 偏差 = 0  THEN '2.准时送达'
                WHEN 偏差 <= 3 THEN '3.延迟1-3天'
                WHEN 偏差 <= 7 THEN '4.延迟4-7天'
                ELSE                '5.延迟7天以上' END AS 交付情况,
           分数
    FROM 配
)
SELECT 交付情况, COUNT(*) AS 订单数,
       ROUND(100*COUNT(*)/SUM(COUNT(*)) OVER (),2) AS 订单占比,
       ROUND(AVG(分数),3)                    AS 平均评分,
       ROUND(100*SUM(分数<=2)/COUNT(*),2)    AS 低评分占比,
       ROUND(100*SUM(分数=1)/COUNT(*),2)     AS 一星占比,
       ROUND(100*SUM(分数=5)/COUNT(*),2)     AS 五星占比
FROM 分档 GROUP BY 交付情况 ORDER BY 交付情况;


/* ===== 查询 2：细分天数档 + 偏差与评分相关系数 ===== */
WITH 交付 AS (
    SELECT 订单ID, DATEDIFF(客户收货时间, 预计送达日期) AS 偏差
    FROM 订单
    WHERE 订单状态 = 'delivered'
      AND 客户收货时间 IS NOT NULL AND 预计送达日期 IS NOT NULL
),
评价 AS (SELECT 订单ID, AVG(评价分数) AS 分数 FROM 订单评价 GROUP BY 订单ID),
配 AS (SELECT d.偏差, e.分数 FROM 交付 d JOIN 评价 e ON e.订单ID = d.订单ID),
分档 AS (
    SELECT CASE WHEN 偏差 <= -15 THEN '01.提前15天以上'
                WHEN 偏差 <=  -8 THEN '02.提前8-14天'
                WHEN 偏差 <=  -3 THEN '03.提前3-7天'
                WHEN 偏差 =   -2 THEN '04.提前2天'
                WHEN 偏差 =   -1 THEN '05.提前1天'
                WHEN 偏差 =    0 THEN '06.准时当天'
                WHEN 偏差 <=   3 THEN '07.延迟1-3天'
                WHEN 偏差 <=   7 THEN '08.延迟4-7天'
                WHEN 偏差 <=  14 THEN '09.延迟8-14天'
                ELSE                   '10.延迟15天以上' END AS 偏差档,
           分数
    FROM 配
)
SELECT 偏差档, COUNT(*) AS 订单数, ROUND(AVG(分数),3) AS 平均评分,
       ROUND(100*SUM(分数<=2)/COUNT(*),2) AS 低评分占比
FROM 分档 GROUP BY 偏差档 ORDER BY 偏差档;

-- 偏差天数与评分的 Pearson 相关系数
WITH 交付 AS (
    SELECT 订单ID, DATEDIFF(客户收货时间, 预计送达日期) AS 偏差
    FROM 订单
    WHERE 订单状态 = 'delivered'
      AND 客户收货时间 IS NOT NULL AND 预计送达日期 IS NOT NULL
),
评价 AS (SELECT 订单ID, AVG(评价分数) AS 分数 FROM 订单评价 GROUP BY 订单ID),
配 AS (SELECT d.偏差 AS x, e.分数 AS y FROM 交付 d JOIN 评价 e ON e.订单ID = d.订单ID)
SELECT COUNT(*) AS 样本,
       ROUND((COUNT(*)*SUM(x*y) - SUM(x)*SUM(y))
             / SQRT((COUNT(*)*SUM(x*x) - SUM(x)*SUM(x))
                   *(COUNT(*)*SUM(y*y) - SUM(y)*SUM(y))),4) AS 偏差与评分_r
FROM 配;


/* ===== 查询 3：延迟单对低评分的"贡献度"（比比率更能说明量级） ===== */
WITH 交付 AS (
    SELECT 订单ID, DATEDIFF(客户收货时间, 预计送达日期) AS 偏差
    FROM 订单
    WHERE 订单状态 = 'delivered'
      AND 客户收货时间 IS NOT NULL AND 预计送达日期 IS NOT NULL
),
评价 AS (SELECT 订单ID, AVG(评价分数) AS 分数 FROM 订单评价 GROUP BY 订单ID),
配 AS (SELECT d.偏差, e.分数 FROM 交付 d JOIN 评价 e ON e.订单ID = d.订单ID)
SELECT COUNT(*)                                  AS 有评价订单,
       SUM(分数 <= 2)                            AS 低评分总数,
       SUM(偏差 > 0 AND 分数 <= 2)               AS 延迟单低评分数,
       ROUND(100*SUM(偏差 > 0 AND 分数 <= 2)/SUM(分数 <= 2),2) AS 延迟单占低评分比例,
       ROUND(100*SUM(偏差 > 0)/COUNT(*),2)       AS 延迟单占订单比例
FROM 配;


/* ===== 查询 4：卖家维度——延迟率分组看评价差异 ===== */
WITH 订单卖家 AS (SELECT DISTINCT 订单ID, 卖家ID FROM 订单商品明细),
评价 AS (SELECT 订单ID, AVG(评价分数) AS 分数 FROM 订单评价 GROUP BY 订单ID),
卖家表现 AS (
    SELECT ov.卖家ID,
           SUM(o.订单状态 = 'delivered')                                     AS 交付单,
           SUM(o.订单状态 = 'delivered'
               AND DATEDIFF(o.客户收货时间, o.预计送达日期) > 0)             AS 延迟单,
           AVG(e.分数)                                                        AS 平均评分,
           SUM(e.分数 <= 2)                                                   AS 低评分数,
           COUNT(e.分数)                                                      AS 评价数
    FROM 订单卖家 ov
    JOIN 订单 o   ON o.订单ID = ov.订单ID
    LEFT JOIN 评价 e ON e.订单ID = ov.订单ID
    GROUP BY ov.卖家ID
),
有效 AS (
    SELECT 卖家ID, 100*延迟单/NULLIF(交付单,0) AS 延迟率, 平均评分,
           100*低评分数/NULLIF(评价数,0) AS 低评分率, 交付单
    FROM 卖家表现
    WHERE 交付单 >= 20 AND 评价数 >= 10          -- 样本门槛
),
分组 AS (
    SELECT CASE WHEN 延迟率 <=  2 THEN '1.延迟率<=2%'
                WHEN 延迟率 <=  5 THEN '2.2-5%'
                WHEN 延迟率 <= 10 THEN '3.5-10%'
                WHEN 延迟率 <= 20 THEN '4.10-20%'
                ELSE                    '5.>20%' END AS 延迟档,
           延迟率, 平均评分, 低评分率, 交付单
    FROM 有效
)
SELECT 延迟档, COUNT(*) AS 卖家数, SUM(交付单) AS 订单合计,
       ROUND(AVG(延迟率),2)  AS 组内平均延迟率,
       ROUND(AVG(平均评分),3) AS 组内平均评分,
       ROUND(AVG(低评分率),2) AS 组内平均低评分率
FROM 分组 GROUP BY 延迟档 ORDER BY 延迟档;

-- 卖家层面的延迟率与评分相关性（804 家）
WITH 订单卖家 AS (SELECT DISTINCT 订单ID, 卖家ID FROM 订单商品明细),
评价 AS (SELECT 订单ID, AVG(评价分数) AS 分数 FROM 订单评价 GROUP BY 订单ID),
卖家表现 AS (
    SELECT ov.卖家ID,
           SUM(o.订单状态='delivered') AS 交付单,
           SUM(o.订单状态='delivered'
               AND DATEDIFF(o.客户收货时间,o.预计送达日期)>0) AS 延迟单,
           AVG(e.分数) AS 平均评分, COUNT(e.分数) AS 评价数
    FROM 订单卖家 ov JOIN 订单 o ON o.订单ID=ov.订单ID
    LEFT JOIN 评价 e ON e.订单ID=ov.订单ID
    GROUP BY ov.卖家ID
),
t AS (SELECT 100*延迟单/NULLIF(交付单,0) AS x, 平均评分 AS y
      FROM 卖家表现 WHERE 交付单 >= 20 AND 评价数 >= 10)
SELECT COUNT(*) AS 卖家数,
       ROUND((COUNT(*)*SUM(x*y) - SUM(x)*SUM(y))
             / SQRT((COUNT(*)*SUM(x*x) - SUM(x)*SUM(x))
                   *(COUNT(*)*SUM(y*y) - SUM(y)*SUM(y))),3) AS 卖家延迟率与评分_r
FROM t;


/* ===== 查询 5：卖家内部配对——控制"卖家固有水平"后再比一次 ===== */
WITH 订单卖家 AS (SELECT DISTINCT 订单ID, 卖家ID FROM 订单商品明细),
评价 AS (SELECT 订单ID, AVG(评价分数) AS 分数 FROM 订单评价 GROUP BY 订单ID),
配 AS (
    SELECT ov.卖家ID,
           DATEDIFF(o.客户收货时间, o.预计送达日期) AS 偏差,
           e.分数
    FROM 订单卖家 ov
    JOIN 订单 o   ON o.订单ID = ov.订单ID
    JOIN 评价 e   ON e.订单ID = ov.订单ID
    WHERE o.订单状态 = 'delivered'
      AND o.客户收货时间 IS NOT NULL AND o.预计送达日期 IS NOT NULL
),
卖家对比 AS (
    SELECT 卖家ID,
           AVG(CASE WHEN 偏差 >  0 THEN 分数 END) AS 延迟单均分,
           AVG(CASE WHEN 偏差 <= 0 THEN 分数 END) AS 准点单均分,
           SUM(偏差 > 0)  AS 延迟单数,
           SUM(偏差 <= 0) AS 准点单数
    FROM 配 GROUP BY 卖家ID
),
配对 AS (
    SELECT 卖家ID, 延迟单均分, 准点单均分, 延迟单均分 - 准点单均分 AS 差值, 延迟单数
    FROM 卖家对比
    WHERE 延迟单数 >= 10 AND 准点单数 >= 10       -- 同一卖家两侧都够样本
)
SELECT COUNT(*) AS 卖家数, SUM(延迟单数) AS 覆盖延迟单,
       ROUND(AVG(延迟单均分),3) AS 延迟单均分,
       ROUND(AVG(准点单均分),3) AS 准点单均分,
       ROUND(AVG(差值),3)       AS 配对平均差,
       ROUND(100*AVG(差值 < 0)*100/100,1) AS 差值为负的卖家占比
FROM 配对;
