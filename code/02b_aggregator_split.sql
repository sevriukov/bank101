-- Чистая матрёшка, шаг 2б (25.12.2026): счета-агрегаторы, в которых смешаны деньги разных листьев. Выполнять после 02_mapping.sql.
-- С марта по сентябрь 2017 г. у части банков счета нерезидентов сведены в 40891, счета граждан и граждан-нерезидентов — в 40892.
-- Основной лист (m.map): 40891 → 33 (предприятия), 40892 → 53 (граждане-резиденты). Доля второго листа — нерезиденты 34
-- и граждане-нерезиденты 54 — берётся у того же банка: среднее из 01.02.2017 и 01.10.2017, отдельно для рублей и валюты,
-- остатка и оборотов. Это оценка, а не отчётные данные. Доля по столбцу неизвестна — берётся доля по итогу остатка; неизвестна и она — 0.
\set ON_ERROR_STOP on
drop table if exists m.agg_split cascade;
create table m.agg_split as
with t as (
  select r.*, mp.ch_id from m.r101 r join m.map mp using (konto, ap, dat)
   where r.dat in ('2017-02-01', '2017-10-01') and r.ap = 2 and r.ii <> 0 and mp.ch_id in (33, 34, 53, 54)),
g as (
  select 40891 konto, 34 ch_id, t.dat, t.regn, (t.ch_id = 34)::int oth, t.ii, t.ir, t.iv, t.ora, t.ova, t.orp, t.ovp from t
   where t.konto in (40802, 40804, 40805, 40806, 40807, 40809, 40811, 40812, 40814, 40815, 40818, 40819, 40821, 40822, 40825, 40891)
  union all
  select 40892, 54, t.dat, t.regn, (t.ch_id = 54)::int, t.ii, t.ir, t.iv, t.ora, t.ova, t.orp, t.ovp from t where t.ch_id in (53, 54)),
s as (
  select konto, ch_id, dat, regn,
         case when sum(ii) > 0 then sum(ii * oth) / sum(ii) end ii,
         case when sum(ir) > 0 then sum(ir * oth) / sum(ir) end ir, case when sum(iv) > 0 then sum(iv * oth) / sum(iv) end iv,
         case when sum(ora) > 0 then sum(ora * oth) / sum(ora) end ora, case when sum(ova) > 0 then sum(ova * oth) / sum(ova) end ova,
         case when sum(orp) > 0 then sum(orp * oth) / sum(orp) end orp, case when sum(ovp) > 0 then sum(ovp * oth) / sum(ovp) end ovp
    from g group by 1, 2, 3, 4),
e as (
  select konto, ch_id, regn, avg(ii) ii, avg(ir) ir, avg(iv) iv, avg(ora) ora, avg(ova) ova, avg(orp) orp, avg(ovp) ovp from s group by 1, 2, 3)
select a.dat, a.regn, a.konto, case a.konto when 40891 then 34 else 54 end ch_id,
       round(least(1, greatest(0, coalesce(e.ir, e.ii, 0))), 6) s_ir, round(least(1, greatest(0, coalesce(e.iv, e.ii, 0))), 6) s_iv,
       round(least(1, greatest(0, coalesce(e.ora, e.ii, 0))), 6) s_ora, round(least(1, greatest(0, coalesce(e.ova, e.ii, 0))), 6) s_ova,
       round(least(1, greatest(0, coalesce(e.orp, e.ii, 0))), 6) s_orp, round(least(1, greatest(0, coalesce(e.ovp, e.ii, 0))), 6) s_ovp
  from m.r101 a left join e on e.regn = a.regn and e.konto = a.konto
 where a.ap = 2 and a.konto in (40891, 40892) and a.dat between '2017-03-01' and '2017-09-01';
-- Строки формы 101 с листом и срочностью; у агрегаторов часть второго листа — отдельной строкой, сумма двух строк равна исходной.
create view m.r101_leaf as
with p as (
  select r.dat, r.regn, r.konto, r.ap, s.ch_id,
         round(coalesce(r.vr, 0) * s.s_ir) vr, round(coalesce(r.vv, 0) * s.s_iv) vv, round(coalesce(r.ora, 0) * s.s_ora) ora, round(coalesce(r.ova, 0) * s.s_ova) ova,
         round(coalesce(r.orp, 0) * s.s_orp) orp, round(coalesce(r.ovp, 0) * s.s_ovp) ovp, round(coalesce(r.ir, 0) * s.s_ir) ir, round(coalesce(r.iv, 0) * s.s_iv) iv
    from m.r101 r join m.agg_split s using (dat, regn, konto) where r.ap = 2)
select r.dat, r.regn, r.konto, r.ap, mp.ch_id, mp.srok, r.vr - coalesce(p.vr, 0) vr, r.vv - coalesce(p.vv, 0) vv, r.vi - coalesce(p.vr + p.vv, 0) vi,
       r.ora - coalesce(p.ora, 0) ora, r.ova - coalesce(p.ova, 0) ova, r.oia - coalesce(p.ora + p.ova, 0) oia,
       r.orp - coalesce(p.orp, 0) orp, r.ovp - coalesce(p.ovp, 0) ovp, r.oip - coalesce(p.orp + p.ovp, 0) oip,
       r.ir - coalesce(p.ir, 0) ir, r.iv - coalesce(p.iv, 0) iv, r.ii - coalesce(p.ir + p.iv, 0) ii
  from m.r101 r join m.map mp using (konto, ap, dat) left join p using (dat, regn, konto, ap)
union all
select p.dat, p.regn, p.konto, p.ap, p.ch_id, mp.srok, p.vr, p.vv, p.vr + p.vv, p.ora, p.ova, p.ora + p.ova, p.orp, p.ovp, p.orp + p.ovp, p.ir, p.iv, p.ir + p.iv
  from p join m.map mp using (konto, ap, dat)
 where p.vr <> 0 or p.vv <> 0 or p.ora <> 0 or p.ova <> 0 or p.orp <> 0 or p.ovp <> 0 or p.ir <> 0 or p.iv <> 0;
