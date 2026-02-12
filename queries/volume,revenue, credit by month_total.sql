SELECT 
    asm.user_name as "ASM",
    bu.code as "BU CODE", 
    bu.name as "BU", 
    CASE 
        WHEN bu.code IS NULL THEN null -- max(asm.total_mk_target) 
        ELSE COALESCE(st.total_mk_target, 0) 
    END AS "Target MK",
    round(COALESCE(sum(vol_sub.vol_mk_current), 0), 1) AS "Volume MK",
    CASE 
        WHEN bu.code IS NULL THEN null -- max(bu_target.total_mk_target) 
        ELSE concat(case when COALESCE(st.total_mk_target, 0) = 0 then 0 else round(sum(vol_sub.vol_mk_current)*100/st.total_mk_target) end, '%')
    END as "% MK",
    CASE 
        WHEN bu.code IS NULL THEN null -- max(bu_target.total_sk_target)  
        ELSE COALESCE(st.total_sk_target, 0) 
    END AS "Target SK",
    round(COALESCE(sum(vol_sub.vol_sk_current), 0), 1) AS "Volume SK",
    CASE 
        WHEN bu.code IS NULL THEN null -- max(bu_target.total_mk_target) 
        ELSE concat(case when COALESCE(st.total_sk_target, 0) = 0 then 0 else round(sum(vol_sub.vol_sk_current)*100/st.total_sk_target) end, '%')
    END as "% SK",
    round(COALESCE(sum(vol_sub.vol_sk_current) + sum(vol_sub.vol_mk_current), 0), 1) as "Current month",
    round(COALESCE(sum(vol_sub.vol_sk_last_year) + sum(vol_sub.vol_mk_last_year), 0), 1) as "Current month (Last year)",
    case when (sum(vol_sub.vol_sk_last_year) + sum(vol_sub.vol_mk_last_year)) = 0 then '0%' else concat(round((COALESCE(sum(vol_sub.vol_sk_current) + sum(vol_sub.vol_mk_current), 0) - COALESCE(sum(vol_sub.vol_sk_last_year) + sum(vol_sub.vol_mk_last_year), 0))*100/(sum(vol_sub.vol_sk_last_year) + sum(vol_sub.vol_mk_last_year))), '%') end as "Periodic",
    round(COALESCE(sum(vol_sub.vol_sk_last_month) + sum(vol_sub.vol_mk_last_month), 0), 1) as "Last month",
    case when (sum(vol_sub.vol_sk_last_month) + sum(vol_sub.vol_mk_last_month)) = 0 then '0%' else concat(round((COALESCE(sum(vol_sub.vol_sk_current) + sum(vol_sub.vol_mk_current), 0) - COALESCE(sum(vol_sub.vol_sk_last_month) + sum(vol_sub.vol_mk_last_month), 0))*100/(sum(vol_sub.vol_sk_last_month) + sum(vol_sub.vol_mk_last_month))), '%') end as "Last month (%)",
    COALESCE(sum(rev.revenue), 0) as "REV",
    COALESCE(SUM(debit.total_receipt_amt), 0) AS "DEBIT", 
    case when (SUM(rev.revenue_last_month) + SUM(rev.revenue_last_2_month) + SUM(rev.revenue_last_3_month)) = 0 then 0 else round(COALESCE(sum(credit.current_balance)/(((SUM(rev.revenue_last_month) + SUM(rev.revenue_last_2_month) + SUM(rev.revenue_last_3_month))/3)/30), 0)) end AS "DSO",
    COALESCE(sum(credit.current_balance), 0) as "CREDIT",
    count(count_cus_ly.customer_id) AS "Customer YTD (Last year)",
    sum(case when (vol_sub.total_order_current_year) > 0 then 1 else 0 end) AS "Customer YTD",
    concat( case when count(count_cus_ly.customer_id) = 0 then 0 else round((sum(case when (vol_sub.total_order_current_year) > 0 then 1 else 0 end)-count(count_cus_ly.customer_id))*100/count(count_cus_ly.customer_id)) end, '%') as "% Gr."
FROM 
    core.customers AS c
    JOIN core.users u ON u.id = c.customer_owner_id AND u.status_code = 'A'
    JOIN core.customer_exts AS ce ON ce.customer_id = c.id AND ce.is_internal_customer = false
    JOIN core.customer_business_units AS cbu ON c.id = cbu.customer_id
    JOIN core.business_units AS bu ON bu.type_code = 'ORGANIZATION' AND bu.code LIKE 'KSM_B%' AND cbu.business_unit_id = bu.id
    LEFT JOIN (
        SELECT 
            business_unit_id, 
            SUM(sk_target) AS total_sk_target, 
            SUM(mk_target) AS total_mk_target
        FROM 
            fin.sales_targets
        WHERE 
            target_type_code = 'PERSONAL' 
            AND (cast({{report_to_date}} AS timestamp) - interval '1 second') BETWEEN from_date AND to_date
        GROUP BY business_unit_id
    ) AS st ON st.business_unit_id = bu.id
    lEFT JOIN (
        SELECT 
            i1.business_unit_id, i1.sold_to_customer_id,
            -- Lấy doanh thu trong tháng báo cáo (từ đầu tháng đến ngày filter)
            SUM(CASE 
                WHEN i1.invoice_date BETWEEN date_trunc('month', cast({{report_to_date}} AS timestamp)) AND cast({{report_to_date}} AS timestamp)
                THEN i1.total_amount ELSE 0 
            END) AS revenue,
            -- Lấy doanh thu của tháng trước
            SUM(CASE 
                WHEN i1.invoice_date BETWEEN date_trunc('month', cast({{report_to_date}} AS timestamp)) - interval '1 month' AND 
                    ((date_trunc('month', cast({{report_to_date}} AS timestamp)) - interval '1 month') + interval '1 month - 1 second')
                THEN i1.total_amount ELSE 0 
            END) AS revenue_last_month,
            -- Lấy doanh thu của 2 tháng trước
            SUM(CASE 
                WHEN i1.invoice_date BETWEEN date_trunc('month', cast({{report_to_date}} AS timestamp)) - interval '2 month' AND 
                    ((date_trunc('month', cast({{report_to_date}} AS timestamp)) - interval '2 month') + interval '1 month - 1 second')
                THEN i1.total_amount ELSE 0 
            END) AS revenue_last_2_month,
            -- Lấy doanh thu của 3 tháng trước
            SUM(CASE 
                WHEN i1.invoice_date BETWEEN date_trunc('month', cast({{report_to_date}} AS timestamp)) - interval '3 month' AND
                    ((date_trunc('month', cast({{report_to_date}} AS timestamp)) - interval '3 month') + interval '1 month - 1 second')
                THEN i1.total_amount ELSE 0 
            END) AS revenue_last_3_month
        FROM 
            core.invoices AS i1
        WHERE 
            -- Chỉ lấy dữ liệu từ 3 tháng trước đến tháng hiện tại
            i1.invoice_date >= date_trunc('month', cast({{report_to_date}} AS timestamp) - interval '3 month') 
            AND i1.invoice_date < date_trunc('month', cast({{report_to_date}} AS timestamp)) + interval '1 month'
            -- Chỉ lấy các hóa đơn thuộc năm hiện tại
            AND date_trunc('year', i1.invoice_date) = date_trunc('year', cast({{report_to_date}} AS timestamp))
            -- Hóa đơn đã gửi third party
            AND i1.invoice_status_code IN ('COMPLETED', 'PENDING_COMPLETE')
            -- Hóa đơn hàng bán
            AND i1.ext_attributes ->> 'TCode' = 'X01'
        GROUP BY 
            i1.business_unit_id, i1.sold_to_customer_id
    ) as rev ON bu.id = rev.business_unit_id and c.id = rev.sold_to_customer_id
    LEFT JOIN (
        SELECT 
            i.sold_to_customer_id,
            -- customer for current year
            (SUM(CASE 
                WHEN i.invoice_date BETWEEN date_trunc('year', cast({{report_to_date}} AS timestamp)) 
                                        AND cast({{report_to_date}} AS timestamp) 
                AND (pc.code = 'MK' or pc.code = 'SK')
                THEN 1 
                ELSE 0 
            END)::NUMERIC) AS total_order_current_year,
            
            -- Volume for current month
            ROUND(SUM(CASE 
                WHEN i.invoice_date BETWEEN date_trunc('month', cast({{report_to_date}} AS timestamp)) 
                                        AND cast({{report_to_date}} AS timestamp) 
                AND pc.code = 'MK'
                THEN ii.units * p.convert_rate2 
                ELSE 0 
            END)::NUMERIC, 2) AS vol_mk_current,
            
            ROUND(SUM(CASE 
                WHEN i.invoice_date BETWEEN date_trunc('month', cast({{report_to_date}} AS timestamp)) 
                                        AND cast({{report_to_date}} AS timestamp)
                AND pc.code = 'SK'
                THEN ii.units * p.convert_rate2 
                ELSE 0 
            END)::NUMERIC, 2) AS vol_sk_current,
            
            -- Volume for last month
            ROUND(SUM(CASE 
                WHEN i.invoice_date BETWEEN date_trunc('month', cast({{report_to_date}} AS timestamp)) - interval '1 month' AND                    
                    (
                        CASE 
                        -- Nếu ngày filter là ngày cuối tháng thì trả về ngày cuối tháng trước
                        WHEN cast({{report_to_date}} AS timestamp)::date = ((date_trunc('month', cast({{report_to_date}} AS timestamp)) + interval '1 month - 1 second'))::date
                        THEN (date_trunc('month', cast({{report_to_date}} AS timestamp)) - interval '1 month') + interval '1 month - 1 second'
                        -- Nếu không, lấy ngày filter trừ đi 1 tháng
                        ELSE cast({{report_to_date}} AS timestamp) - interval '1 month' END
                    )
                AND pc.code = 'MK'
                THEN ii.units * p.convert_rate2 
                ELSE 0 
            END)::NUMERIC, 2) AS vol_mk_last_month,
            
            ROUND(SUM(CASE 
                WHEN i.invoice_date BETWEEN date_trunc('month', cast({{report_to_date}} AS timestamp)) - interval '1 month' AND
                    (
                        CASE 
                        -- Nếu ngày filter là ngày cuối tháng thì trả về ngày cuối tháng trước
                        WHEN cast({{report_to_date}} AS timestamp)::date = ((date_trunc('month', cast({{report_to_date}} AS timestamp)) + interval '1 month - 1 second'))::date
                        THEN (date_trunc('month', cast({{report_to_date}} AS timestamp)) - interval '1 month') + interval '1 month - 1 second'
                        -- Nếu không, lấy ngày filter trừ đi 1 tháng
                        ELSE cast({{report_to_date}} AS timestamp) - interval '1 month' END
                    )
                AND pc.code = 'SK'
                THEN ii.units * p.convert_rate2 
                ELSE 0 
            END)::NUMERIC, 2) AS vol_sk_last_month,
            
            -- Volume for the same month last year
            ROUND(SUM(CASE 
                WHEN i.invoice_date BETWEEN date_trunc('month', cast({{report_to_date}} AS timestamp) - interval '1 year') 
                                        AND cast({{report_to_date}} AS timestamp) - interval '1 year'
                AND pc.code = 'MK'
                THEN ii.units * p.convert_rate2 
                ELSE 0 
            END)::NUMERIC, 2) AS vol_mk_last_year,
            
            ROUND(SUM(CASE 
                WHEN i.invoice_date BETWEEN date_trunc('month', cast({{report_to_date}} AS timestamp) - interval '1 year') 
                                        AND cast({{report_to_date}} AS timestamp) - interval '1 year'
                AND pc.code = 'SK'
                THEN ii.units * p.convert_rate2 
                ELSE 0 
            END)::NUMERIC, 2) AS vol_sk_last_year
            
        FROM core.invoices i
            JOIN core.invoice_items ii ON i.id = ii.invoice_id
            JOIN core.products p ON ii.product_id = p.id
            JOIN core.product_categories pc ON p.product_category_id = pc.id
            left join core.invoice_accts ia on ia.invoice_id = i.id and ia.third_party_code = 'FBS'
        WHERE 
            -- Lấy HĐ từ đầu năm ngoái
            i.invoice_date > date_trunc('year', cast({{report_to_date}} AS timestamp)) - interval '1 year'
            -- Invoice status
            AND i.invoice_status_code IN ('COMPLETED', 'PENDING_COMPLETE') 
            AND i.invoice_status_type = 'InvoiceStatus'
            -- Filter by TCode
            AND COALESCE((ia.ext_attributes ->> 'TxnType'), (i.ext_attributes ->> 'TCode')) IN ('X01', 'X09', 'X13')
        GROUP BY i.sold_to_customer_id
    ) AS vol_sub ON vol_sub.sold_to_customer_id = c.id
    -- customer YTD (last year)
    LEFT JOIN (
        SELECT
            c.id as customer_id
        FROM core.customers c
            JOIN core.customer_exts ce on ce.is_internal_customer = false and ce.customer_id = c.id
        WHERE
            exists (select 1 
                    from core.orders o 
                        JOIN core.order_items oi on oi.order_id = o.id
                        JOIN core.products p ON oi.product_id = p.id
                        JOIN core.product_categories pc ON p.product_category_id = pc.id 
                    where o.customer_id = c.id and o.order_status_code in ('SOLD', 'APPROVE', 'DELIVERED') and o.order_status_type = 'OrderStatus' 
                        and o.order_type_code in ('SCHEDULING_AGREEMENT', 'RUSH_ORDER', 'HOLD_ORDER') and o.order_type_type = 'OrderType' and (pc.code = 'MK' or pc.code = 'SK')
                        -- Lọc đơn hàng từ đầu năm ngoái đến ngày filter của năm ngoái
                        AND o.created_date BETWEEN date_trunc('year', cast({{report_to_date}} AS timestamp)) - interval '1 year'
                              AND cast({{report_to_date}} AS timestamp) - interval '1 year'
                    limit 1)
    ) AS count_cus_ly ON count_cus_ly.customer_id = c.id
    --get công nợ
    LEFT JOIN (
            SELECT  c.id as customer_id, "c"."code" AS "customer_code",  
                        sum(coalesce(un_ap.un_applied_doc_amt, 0) + coalesce(a_d_r.doc_balance, 0)) as current_balance
            FROM fin."ar_doc_balances" AS "a_d_r" 
        	    JOIN core."customers" AS "c" ON "c"."id" = "a_d_r"."customer_id" and "c"."customer_status_code" IN ('IN_USED', 'VERIFIED', 'CANCEL') and c.code is not null
        	    JOIN core."customer_exts" AS "ext" on "c"."id" = "ext"."customer_id" and "ext".is_internal_customer = false
        	    LEFT JOIN (SELECT sum(aad.applied_doc_amt) as un_applied_doc_amt, "aad"."applied_doc_id" as doc_id 
        	        	FROM fin."ar_applied_docs" AS "aad"
        		        WHERE aad.created_date::timestamptz > cast({{report_to_date}} AS timestamp)
        		            and not exists (SELECT * from fin.ar_doc_balances adb_1 
        		                            where adb_1.doc_id = "aad"."applying_doc_id" 
        		                                    and adb_1.affected_date::timestamptz <= cast({{report_to_date}} AS timestamp)
        		                                    and adb_1."doc_type_code" IN ('PAYMENT', 'CREDIT_MEMO', 'DEBIT_WRITE_OFF')
        		                            )
        		        GROUP BY "aad"."applied_doc_id") AS "un_ap" 
        		    ON ("un_ap"."doc_id" = "a_d_r"."doc_id")
            WHERE "a_d_r"."doc_type_code" IN ('INVOICE', 'DEBIT_MEMO', 'FIN_CHARGE', 'CASH_SALES', 'CREDIT_WRITE_OFF') and a_d_r.affected_date::timestamptz <= cast({{report_to_date}} AS timestamp)
            GROUP BY c.id, c.code
        ) as credit on credit.customer_id = c.id
    LEFT JOIN (
        SELECT
            rcpt.customer_id, sum(rcpt.receipt_amt) as total_receipt_amt
         FROM fin.receipts rcpt
         where rcpt.status_code = 'CONFIRMED' 
            and (rcpt.record_date BETWEEN date_trunc('month', cast({{report_to_date}} AS timestamp)) and cast({{report_to_date}} AS timestamp))
         group by rcpt.customer_id
    ) as debit on debit.customer_id = c.id
    LEFT JOIN (
        select u.id as user_id, u.name as user_name, bu.id as business_unit_id, sum(st.mk_target) as total_mk_target, sum(st.sk_target) as total_sk_target
        from core.users u 
            join core.user_business_units ubu on ubu.user_id = u.id
            join core.business_units bu on bu.id = ubu.business_unit_id
            join core.user_to_roles utr on utr.user_id = u.id
            join core.role_to_permissions rtp on rtp.id = utr.role_to_permission_id
            left join fin.sales_targets st on st.business_unit_id = bu.id and st.target_type_code = 'PERSONAL'
        where rtp.role_name = 'MK.ASM' and u.status_code = 'A' and bu.code != 'KSM_B13' and u.id != '6dfaa949-c170-469d-948b-5e14fcc4d02c'
        group by u.id, u.name, bu.id
    ) as asm on asm.business_unit_id = bu.id
WHERE 
    u.status_code = 'A' and c.customer_status_code in ('IN_USED', 'VERIFIED', 'CANCEL')
    -- -- không lấy data của Cao Hoàng Anh và Nguyễn Thị Thùy Liên, Vũ Đoàn Hải Dũng
    -- and bu.code != 'KSM_B13' 
    -- and u.id not in ('0af042ed-65ab-4d95-97ad-97dff3c33127', 'c9561afb-11cc-432d-95fa-072a67b69b54', '6dfaa949-c170-469d-948b-5e14fcc4d02c')
GROUP BY 
    GROUPING SETS (
        (asm.user_name, bu.code, bu.name, st.total_mk_target, st.total_sk_target),  -- Các dòng chi tiết theo asm
        (asm.user_name)           
    )
having not (asm.user_name is null and bu.code is null and bu.name is null)
order by asm.user_name, bu.code desc