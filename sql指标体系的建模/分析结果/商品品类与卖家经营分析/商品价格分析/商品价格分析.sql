USE olist;

/* ===== 查询 1：五档价格区间的核心指标 ===== */
WITH 明细 AS (
    SELECT d.订单ID, d.商品单价, d.运费,
           CASE WHEN d.商品单价 <= 34.90  THEN '1.低价(<=34.9)'
                WHEN d.商品单价 <= 59.00  THEN '2.中低价(34.9-59)'
                WHEN d.商品单价 <= 95.00  THEN '3.中价(59-95)'
                WHEN d.商品单价 <= 150.00 THEN '4.中高价(95-150)'
                ELSE '5.高价(>150)' END AS 价格档
    FROM 订单商品明细 d
),
交易 AS (
    SELECT 价格档, COUNT(*) AS 明细行数, ROUND(SUM(商品单价),2) AS 商品金额,
           ROUND(SUM(运费),2) AS 运费总额, ROUND(AVG(商品单价),2) AS 平均单价,
           ROUND(100*SUM(运费)/(SUM(商品单价)+SUM(运费)),2) AS 运费占比
    FROM 明细 GROUP BY 价格档
),
订单档 AS (SELECT DISTINCT 订单ID, 价格档 FROM 明细),
评价 AS (SELECT 订单ID, AVG(评价分数) AS 分数 FROM 订单评价 GROUP BY 订单ID),
品评 AS (
    SELECT o.价格档, COUNT(*) AS 评价订单数, ROUND(AVG(e.分数),2) AS 平均评分,
           ROUND(100*SUM(e.分数>=4)/COUNT(*),2) AS 好评率,
           ROUND(100*SUM(e.分数<=2)/COUNT(*),2) AS 差评率
    FROM 订单档 o JOIN 评价 e ON e.订单ID = o.订单ID
    GROUP BY o.价格档
)
SELECT t.价格档, t.明细行数,
       ROUND(100*t.明细行数/SUM(t.明细行数) OVER (),2) AS 行数占比,
       t.商品金额,
       ROUND(100*t.商品金额/SUM(t.商品金额) OVER (),2) AS 金额占比,
       t.平均单价, t.运费总额, t.运费占比,
       v.评价订单数, v.平均评分, v.好评率, v.差评率
FROM 交易 t LEFT JOIN 品评 v ON v.价格档 = t.价格档
ORDER BY t.价格档;


/* ===== 查询 2：各价格档的评分分布（看结构，不只看均值） ===== */
WITH 订单档 AS (
    SELECT DISTINCT 订单ID,
           CASE WHEN 商品单价 <= 34.90  THEN '1.低价(<=34.9)'
                WHEN 商品单价 <= 59.00  THEN '2.中低价(34.9-59)'
                WHEN 商品单价 <= 95.00  THEN '3.中价(59-95)'
                WHEN 商品单价 <= 150.00 THEN '4.中高价(95-150)'
                ELSE '5.高价(>150)' END AS 价格档
    FROM 订单商品明细
),
评价 AS (SELECT 订单ID, AVG(评价分数) AS 分数 FROM 订单评价 GROUP BY 订单ID)
SELECT d.价格档, COUNT(*) AS 评价订单,
       ROUND(100*SUM(e.分数=1)/COUNT(*),2) AS 一星占比,
       ROUND(100*SUM(e.分数=2)/COUNT(*),2) AS 二星占比,
       ROUND(100*SUM(e.分数=3)/COUNT(*),2) AS 三星占比,
       ROUND(100*SUM(e.分数=4)/COUNT(*),2) AS 四星占比,
       ROUND(100*SUM(e.分数=5)/COUNT(*),2) AS 五星占比
FROM 订单档 d JOIN 评价 e ON e.订单ID = d.订单ID
GROUP BY d.价格档 ORDER BY d.价格档;


/* ===== 查询 3：价格与评分的相关系数（订单级，Pearson） ===== */
WITH 订单 AS (
    SELECT 订单ID, AVG(商品单价) AS 平均单价,
           SUM(运费)/NULLIF(SUM(商品单价),0) AS 运费比
    FROM 订单商品明细 GROUP BY 订单ID
),
评价 AS (SELECT 订单ID, AVG(评价分数) AS 分数 FROM 订单评价 GROUP BY 订单ID),
配 AS (SELECT o.平均单价 AS x, o.运费比 AS z, e.分数 AS y
       FROM 订单 o JOIN 评价 e ON e.订单ID = o.订单ID)
SELECT COUNT(*) AS 样本订单,
       ROUND((COUNT(*)*SUM(x*y) - SUM(x)*SUM(y))
             / SQRT((COUNT(*)*SUM(x*x) - SUM(x)*SUM(x))
                   *(COUNT(*)*SUM(y*y) - SUM(y)*SUM(y))),4) AS 价格与评分_r,
       ROUND((COUNT(*)*SUM(z*y) - SUM(z)*SUM(y))
             / SQRT((COUNT(*)*SUM(z*z) - SUM(z)*SUM(z))
                   *(COUNT(*)*SUM(y*y) - SUM(y)*SUM(y))),4) AS 运费比与评分_r,
       ROUND((COUNT(*)*SUM(x*z) - SUM(x)*SUM(z))
             / SQRT((COUNT(*)*SUM(x*x) - SUM(x)*SUM(x))
                   *(COUNT(*)*SUM(z*z) - SUM(z)*SUM(z))),4) AS 价格与运费比_r
FROM 配;
/* ===== 查询 4：配送时长与评分的相关系数（对照组） ===== */
WITH 订单 AS (
    SELECT 订单ID, DATEDIFF(客户收货时间, 下单时间) AS 配送天数
    FROM 订单
    WHERE 订单状态 = 'delivered' AND 客户收货时间 IS NOT NULL
),
评价 AS (SELECT 订单ID, AVG(评价分数) AS 分数 FROM 订单评价 GROUP BY 订单ID),
配 AS (SELECT o.配送天数 AS x, e.分数 AS y FROM 订单 o JOIN 评价 e ON e.订单ID = o.订单ID)
SELECT COUNT(*) AS 样本订单,
       ROUND((COUNT(*)*SUM(x*y) - SUM(x)*SUM(y))
             / SQRT((COUNT(*)*SUM(x*x) - SUM(x)*SUM(x))
                   *(COUNT(*)*SUM(y*y) - SUM(y)*SUM(y))),4) AS 配送天数与评分_r
FROM 配;
