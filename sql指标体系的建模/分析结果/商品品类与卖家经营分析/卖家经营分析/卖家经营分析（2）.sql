/* ===== 查询 2：分层汇总（4 行，看整体格局） ===== */
WITH 订单卖家 AS (SELECT DISTINCT 订单ID, 卖家ID FROM 订单商品明细),
交易 AS (SELECT 卖家ID, COUNT(DISTINCT 订单ID) 订单数, SUM(商品单价) 金额,
                AVG(商品单价) 均价, AVG(运费) 平均运费, SUM(运费) 运费
         FROM 订单商品明细 GROUP BY 卖家ID),
履约 AS (SELECT ov.卖家ID, COUNT(*) 履约订单数, SUM(o.订单状态='delivered') 交付单,
                SUM(DATE(o.客户收货时间)>DATE(o.预计送达日期)) 延期单
         FROM 订单卖家 ov JOIN 订单 o ON o.订单ID=ov.订单ID GROUP BY ov.卖家ID),
评价 AS (SELECT 订单ID, AVG(评价分数) 分数 FROM 订单评价 GROUP BY 订单ID),
评卖 AS (SELECT ov.卖家ID, COUNT(*) 评价数, AVG(r.分数) 评分, SUM(r.分数<=2) 差评数
         FROM 订单卖家 ov JOIN 评价 r ON r.订单ID=ov.订单ID GROUP BY ov.卖家ID),
增长 AS (SELECT d.卖家ID,
                SUM(CASE WHEN o.下单时间>='2017-09-01' AND o.下单时间<'2018-03-01'
                         THEN d.商品单价 ELSE 0 END) 前期金额,
                SUM(CASE WHEN o.下单时间>='2018-03-01' THEN d.商品单价 ELSE 0 END) 后期金额
         FROM 订单商品明细 d JOIN 订单 o ON o.订单ID=d.订单ID GROUP BY d.卖家ID),
阈值 AS (SELECT MAX(CASE WHEN rn=CEIL(n*0.9) THEN 金额 END) 金额P90
         FROM (SELECT 金额, ROW_NUMBER() OVER (ORDER BY 金额) rn, COUNT(*) OVER () n
               FROM (SELECT SUM(商品单价) 金额 FROM 订单商品明细 GROUP BY 卖家ID) y) x),
分层 AS (
    SELECT t.金额, t.订单数, t.均价, t.平均运费,
           ROUND(100*t.运费/(t.金额+t.运费),2) 运费占比,
           ROUND(100*l.交付单/l.履约订单数,2) 交付率,
           ROUND(100*l.延期单/NULLIF(l.交付单,0),2) 延时率,
           ROUND(e.评分,2) 评分, ROUND(100*e.差评数/e.评价数,2) 差评率,
           CASE WHEN t.订单数>=20 AND (100*l.延期单/NULLIF(l.交付单,0)>=15
                                       OR 100*e.差评数/e.评价数>=25) THEN '1.风险卖家'
                WHEN t.金额 >= (SELECT 金额P90 FROM 阈值) THEN '2.核心卖家'
                WHEN g.前期金额>=500 AND g.后期金额>=g.前期金额*2
                     AND t.金额 < (SELECT 金额P90 FROM 阈值) THEN '3.成长卖家'
                ELSE '4.普通卖家' END 卖家分层
    FROM 交易 t JOIN 履约 l ON l.卖家ID=t.卖家ID
    LEFT JOIN 评卖 e ON e.卖家ID=t.卖家ID
    JOIN 增长 g ON g.卖家ID=t.卖家ID
)
SELECT 卖家分层, COUNT(*) 卖家数,
       ROUND(100*COUNT(*)/SUM(COUNT(*)) OVER (),2) 卖家占比,
       SUM(订单数) 订单合计, ROUND(SUM(金额),2) 金额合计,
       ROUND(100*SUM(金额)/SUM(SUM(金额)) OVER (),2) 金额占比,
       ROUND(AVG(金额),2) 卖家均金额, ROUND(AVG(均价),2) 平均商品价,
       ROUND(AVG(平均运费),2) 平均运费, ROUND(AVG(运费占比),2) 平均运费占比,
       ROUND(AVG(交付率),2) 平均交付率, ROUND(AVG(延时率),2) 平均延时率,
       ROUND(AVG(评分),2) 平均评分, ROUND(AVG(差评率),2) 平均差评率
FROM 分层 GROUP BY 卖家分层 ORDER BY 金额合计 DESC;
