-- ============================================================
-- CA1: USER-DEFINED FUNCTIONS
-- Run this file after CreateDbTable.sql and SeedData.sql.
--
-- Error codes raised by these functions (the app maps them to HTTP status):
--   P0001  validation error            -> 400 Bad Request
--   P0002  record not found            -> 404 Not Found
--   42501  not allowed (access control) -> 403 Forbidden
-- ============================================================


-- ============================================================
-- REVIEW: create_review
-- A member may review a product only if they have a COMPLETED
-- order containing it, and only once per product.
-- ============================================================
CREATE OR REPLACE FUNCTION public.create_review(
    p_member_id   INTEGER,
    p_product_id  INTEGER,
    p_rating      INTEGER,
    p_review_text TEXT
)
RETURNS SETOF public.review
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_product_id IS NULL THEN
        RAISE EXCEPTION 'Product ID is required.';
    END IF;

    -- 1. Check the inputs
    IF p_rating IS NULL OR p_rating < 1 OR p_rating > 5 THEN
        RAISE EXCEPTION 'Rating must be a whole number from 1 to 5.';
    END IF;

    IF p_review_text IS NULL OR TRIM(p_review_text) = '' THEN
        RAISE EXCEPTION 'Review text cannot be empty.';
    END IF;

    IF LENGTH(TRIM(p_review_text)) > 1000 THEN
        RAISE EXCEPTION 'Review text cannot be longer than 1000 characters.';
    END IF;

    -- 2. Check the member and product exist
    IF NOT EXISTS (SELECT 1 FROM public.member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member % does not exist.', p_member_id
            USING ERRCODE = 'P0002';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM public.product WHERE id = p_product_id) THEN
        RAISE EXCEPTION 'Product % does not exist.', p_product_id
            USING ERRCODE = 'P0002';
    END IF;

    -- 3. Business rule: must have bought it in a COMPLETED order
    IF NOT EXISTS (
        SELECT 1
        FROM public.sale_order so
        JOIN public.sale_order_item soi ON soi.sale_order_id = so.id
        WHERE so.member_id   = p_member_id
          AND soi.product_id = p_product_id
          AND so.status      = 'COMPLETED'
    ) THEN
        RAISE EXCEPTION 'You can only review products from your completed orders.'
            USING ERRCODE = '42501';
    END IF;

    -- 4. Business rule: one review per member per product
    IF EXISTS (
        SELECT 1 FROM public.review
        WHERE member_id = p_member_id AND product_id = p_product_id
    ) THEN
        RAISE EXCEPTION 'You have already reviewed this product. Please update your existing review instead.';
    END IF;

    -- 5. All checks passed: insert and return the new review
    RETURN QUERY
    INSERT INTO public.review (member_id, product_id, rating, review_text)
    VALUES (p_member_id, p_product_id, p_rating, TRIM(p_review_text))
    RETURNING *;
END;
$$;


-- ============================================================
-- REVIEW: update_review
-- Only the review's author can update it.
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_review(
    p_member_id   INTEGER,
    p_review_id   INTEGER,
    p_rating      INTEGER,
    p_review_text TEXT
)
RETURNS SETOF public.review
LANGUAGE plpgsql
AS $$
DECLARE
    v_owner_id INTEGER;
BEGIN
    IF p_review_id IS NULL THEN
        RAISE EXCEPTION 'Review ID is required.';
    END IF;

    -- 1. Check the inputs
    IF p_rating IS NULL OR p_rating < 1 OR p_rating > 5 THEN
        RAISE EXCEPTION 'Rating must be a whole number from 1 to 5.';
    END IF;

    IF p_review_text IS NULL OR TRIM(p_review_text) = '' THEN
        RAISE EXCEPTION 'Review text cannot be empty.';
    END IF;

    IF LENGTH(TRIM(p_review_text)) > 1000 THEN
        RAISE EXCEPTION 'Review text cannot be longer than 1000 characters.';
    END IF;

    -- 2. Find the review's owner
    SELECT member_id INTO v_owner_id
    FROM public.review
    WHERE id = p_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review % does not exist.', p_review_id
            USING ERRCODE = 'P0002';
    END IF;

    -- 3. Access control: only the author can update
    IF v_owner_id <> p_member_id THEN
        RAISE EXCEPTION 'You can only update your own reviews.'
            USING ERRCODE = '42501';
    END IF;

    -- 4. Update and return the updated review
    RETURN QUERY
    UPDATE public.review
    SET rating      = p_rating,
        review_text = TRIM(p_review_text),
        updated_at  = NOW()
    WHERE id = p_review_id
    RETURNING *;
END;
$$;


-- ============================================================
-- REVIEW: delete_review
-- Only the review's author can delete it. All comments on the
-- review are deleted with it (ON DELETE CASCADE on comment.review_id).
-- Returns the deleted review id and how many comments were removed.
-- ============================================================
CREATE OR REPLACE FUNCTION public.delete_review(
    p_member_id INTEGER,
    p_review_id INTEGER
)
RETURNS TABLE (review_id INTEGER, comments_deleted INTEGER)
LANGUAGE plpgsql
AS $$
DECLARE
    v_owner_id       INTEGER;
    v_comment_count  INTEGER;
BEGIN
    IF p_review_id IS NULL THEN
        RAISE EXCEPTION 'Review ID is required.';
    END IF;

    -- 1. Find the review's owner
    SELECT r.member_id INTO v_owner_id
    FROM public.review r
    WHERE r.id = p_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review % does not exist.', p_review_id
            USING ERRCODE = 'P0002';
    END IF;

    -- 2. Access control: only the author can delete
    IF v_owner_id <> p_member_id THEN
        RAISE EXCEPTION 'You can only delete your own reviews.'
            USING ERRCODE = '42501';
    END IF;

    -- 3. Count the comments that will be removed with it
    SELECT COUNT(*) INTO v_comment_count
    FROM public.comment c
    WHERE c.review_id = p_review_id;

    -- 4. Delete the review (its comments are deleted by the cascade)
    DELETE FROM public.review r WHERE r.id = p_review_id;

    RETURN QUERY SELECT p_review_id, v_comment_count;
END;
$$;


-- ============================================================
-- REVIEW: get_reviews
-- All reviews written by one member, newest change first.
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_reviews(
    p_member_id INTEGER
)
RETURNS TABLE (
    review_id    INTEGER,
    product_id   INTEGER,
    product_name VARCHAR,
    rating       SMALLINT,
    review_text  TEXT,
    created_at   TIMESTAMP,
    updated_at   TIMESTAMP
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.member m WHERE m.id = p_member_id) THEN
        RAISE EXCEPTION 'Member % does not exist.', p_member_id
            USING ERRCODE = 'P0002';
    END IF;

    RETURN QUERY
    SELECT r.id, r.product_id, p.name, r.rating, r.review_text,
           r.created_at, r.updated_at
    FROM public.review r
    JOIN public.product p ON p.id = r.product_id
    WHERE r.member_id = p_member_id
    ORDER BY r.updated_at DESC;
END;
$$;


-- ============================================================
-- COMMENT: create_comment
--   p_parent_comment_id NULL     -> top-level comment on the review
--   p_parent_comment_id NOT NULL -> reply to that comment
-- Rules:
--   * The review's author cannot post a top-level comment on their own review.
--   * The review's author may reply, but only to comments by other members.
--   * A reply must be on the same review as its parent, and the parent
--     must not be deleted.
-- ============================================================
CREATE OR REPLACE FUNCTION public.create_comment(
    p_member_id         INTEGER,
    p_review_id         INTEGER,
    p_parent_comment_id INTEGER,
    p_comment_text      TEXT
)
RETURNS SETOF public.comment
LANGUAGE plpgsql
AS $$
DECLARE
    v_review_author  INTEGER;
    v_parent_review  INTEGER;
    v_parent_author  INTEGER;
    v_parent_deleted TIMESTAMP;
BEGIN
    IF p_review_id IS NULL THEN
        RAISE EXCEPTION 'Review ID is required.';
    END IF;

    -- 1. Check the input
    IF p_comment_text IS NULL OR TRIM(p_comment_text) = '' THEN
        RAISE EXCEPTION 'Comment cannot be empty.';
    END IF;

    IF LENGTH(TRIM(p_comment_text)) > 500 THEN
        RAISE EXCEPTION 'Comment cannot be longer than 500 characters.';
    END IF;

    -- 2. Check the member and review exist
    IF NOT EXISTS (SELECT 1 FROM public.member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member % does not exist.', p_member_id
            USING ERRCODE = 'P0002';
    END IF;

    SELECT member_id INTO v_review_author
    FROM public.review
    WHERE id = p_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review % does not exist.', p_review_id
            USING ERRCODE = 'P0002';
    END IF;

    IF p_parent_comment_id IS NULL THEN
        -- 3a. Top-level comment: the review's author may not post one
        IF p_member_id = v_review_author THEN
            RAISE EXCEPTION 'You cannot comment on your own review. You can reply to comments from other members instead.'
                USING ERRCODE = '42501';
        END IF;
    ELSE
        -- 3b. Reply: check the parent comment
        SELECT review_id, member_id, deleted_at
        INTO v_parent_review, v_parent_author, v_parent_deleted
        FROM public.comment
        WHERE id = p_parent_comment_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Comment % does not exist.', p_parent_comment_id
                USING ERRCODE = 'P0002';
        END IF;

        IF v_parent_review <> p_review_id THEN
            RAISE EXCEPTION 'Comment % does not belong to review %.', p_parent_comment_id, p_review_id;
        END IF;

        IF v_parent_deleted IS NOT NULL THEN
            RAISE EXCEPTION 'You cannot reply to a deleted comment.';
        END IF;

        -- The review's author may only reply to other members' comments
        IF p_member_id = v_review_author AND v_parent_author = p_member_id THEN
            RAISE EXCEPTION 'As the review author, you can only reply to comments from other members.'
                USING ERRCODE = '42501';
        END IF;
    END IF;

    -- 4. All checks passed: insert and return the new comment
    RETURN QUERY
    INSERT INTO public.comment (review_id, member_id, parent_comment_id, comment_text)
    VALUES (p_review_id, p_member_id, p_parent_comment_id, TRIM(p_comment_text))
    RETURNING *;
END;
$$;


-- ============================================================
-- COMMENT: get_comments
-- Returns every comment on a review as a tree, using a recursive
-- query. Rows come back in display order (each comment followed by
-- its replies), with a depth the page uses for indentation.
-- Deleted comments that still have replies show as '[deleted]'.
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_comments(
    p_review_id INTEGER
)
RETURNS TABLE (
    comment_id        INTEGER,
    parent_comment_id INTEGER,
    member_id         INTEGER,
    member_username   VARCHAR,
    comment_text      TEXT,
    created_at        TIMESTAMP,
    is_deleted        BOOLEAN,
    depth             INTEGER
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_review_id IS NULL THEN
        RAISE EXCEPTION 'Review ID is required.';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM public.review r WHERE r.id = p_review_id) THEN
        RAISE EXCEPTION 'Review % does not exist.', p_review_id
            USING ERRCODE = 'P0002';
    END IF;

    RETURN QUERY
    WITH RECURSIVE comment_tree AS (
        -- Anchor: top-level comments on this review
        SELECT c.id, c.parent_comment_id, c.member_id, c.comment_text,
               c.created_at, c.deleted_at,
               0 AS depth,
               ARRAY[c.id] AS sort_path
        FROM public.comment c
        WHERE c.review_id = p_review_id
          AND c.parent_comment_id IS NULL

        UNION ALL

        -- Recursive step: replies to comments already in the tree
        SELECT c.id, c.parent_comment_id, c.member_id, c.comment_text,
               c.created_at, c.deleted_at,
               ct.depth + 1,
               ct.sort_path || c.id
        FROM public.comment c
        JOIN comment_tree ct ON c.parent_comment_id = ct.id
    )
    SELECT ct.id,
           ct.parent_comment_id,
           CASE WHEN ct.deleted_at IS NULL THEN ct.member_id END,
           CASE WHEN ct.deleted_at IS NULL THEN m.username END,
           CASE WHEN ct.deleted_at IS NULL THEN ct.comment_text ELSE '[deleted]' END,
           ct.created_at,
           ct.deleted_at IS NOT NULL,
           ct.depth
    FROM comment_tree ct
    JOIN public.member m ON m.id = ct.member_id
    ORDER BY ct.sort_path;
END;
$$;


-- ============================================================
-- COMMENT: delete_comment
-- Only the comment's author can delete it.
--   * No replies  -> row is removed (HARD delete).
--   * Has replies -> row is kept but marked deleted (SOFT delete), so
--                    other members' replies are not lost.
-- After a hard delete, any soft-deleted parent that is left with no
-- replies is also removed, so empty '[deleted]' placeholders don't pile up.
-- ============================================================
CREATE OR REPLACE FUNCTION public.delete_comment(
    p_member_id  INTEGER,
    p_comment_id INTEGER
)
RETURNS TABLE (comment_id INTEGER, delete_type VARCHAR)
LANGUAGE plpgsql
AS $$
DECLARE
    v_author  INTEGER;
    v_deleted TIMESTAMP;
    v_parent  INTEGER;
BEGIN
    IF p_comment_id IS NULL THEN
        RAISE EXCEPTION 'Comment ID is required.';
    END IF;

    -- 1. Find the comment
    SELECT c.member_id, c.deleted_at, c.parent_comment_id
    INTO v_author, v_deleted, v_parent
    FROM public.comment c
    WHERE c.id = p_comment_id;

    IF NOT FOUND OR v_deleted IS NOT NULL THEN
        RAISE EXCEPTION 'Comment % does not exist or has already been deleted.', p_comment_id
            USING ERRCODE = 'P0002';
    END IF;

    -- 2. Access control: only the author can delete
    IF v_author <> p_member_id THEN
        RAISE EXCEPTION 'You can only delete your own comments.'
            USING ERRCODE = '42501';
    END IF;

    -- 3a. Has replies: soft delete
    IF EXISTS (SELECT 1 FROM public.comment c WHERE c.parent_comment_id = p_comment_id) THEN
        UPDATE public.comment c
        SET deleted_at = NOW()
        WHERE c.id = p_comment_id;

        RETURN QUERY SELECT p_comment_id, 'SOFT'::VARCHAR;
        RETURN;
    END IF;

    -- 3b. No replies: hard delete
    DELETE FROM public.comment c WHERE c.id = p_comment_id;

    -- 4. Clean up soft-deleted parents that now have no replies left
    WHILE v_parent IS NOT NULL LOOP
        EXIT WHEN NOT EXISTS (
            SELECT 1 FROM public.comment c
            WHERE c.id = v_parent AND c.deleted_at IS NOT NULL
        );
        EXIT WHEN EXISTS (
            SELECT 1 FROM public.comment c WHERE c.parent_comment_id = v_parent
        );

        DELETE FROM public.comment c
        WHERE c.id = v_parent
        RETURNING c.parent_comment_id INTO v_parent;
    END LOOP;

    RETURN QUERY SELECT p_comment_id, 'HARD'::VARCHAR;
END;
$$;


-- ============================================================
-- ADMIN DASHBOARD: get_sale_order_summary
-- Joins member, sale_order, sale_order_item and product, then:
--   FILTER  by date range, gender, product type, order status, age group
--           (NULL = no filter)
--   GROUP   by p_group_by:
--             'none'         one row per order line (detailed view)
--             'product'      sales per product (top-selling products)
--             'product_type' sales per category
--             'member'       spending per member
--             'gender'       spending per gender
--             'age_group'    spending per age group
--             'month'        sales per month
--             'status'       orders per status
--   SORT    by p_sort_by: 'latest_date', 'total_amount', 'order_count',
--           'quantity' (highest first) or 'name' (A-Z)
-- GROUPING SETS adds one extra row (is_total = TRUE) with the grand totals
-- for everything that matched the filters; the dashboard's stat cards use it.
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_sale_order_summary(
    p_start_date   DATE    DEFAULT NULL,
    p_end_date     DATE    DEFAULT NULL,
    p_gender       CHAR    DEFAULT NULL,
    p_product_type VARCHAR DEFAULT NULL,
    p_status       VARCHAR DEFAULT NULL,
    p_age_group    VARCHAR DEFAULT NULL,
    p_group_by     VARCHAR DEFAULT 'none',
    p_sort_by      VARCHAR DEFAULT 'latest_date'
)
RETURNS TABLE (
    is_total        BOOLEAN,   -- TRUE for the grand-total row
    group_label     TEXT,      -- customer (detailed view) or the group's name
    order_id        INTEGER,   -- detailed view only
    order_date      TIMESTAMP, -- detailed: order date; grouped: latest order in group
    customer_name   VARCHAR,   -- detailed view only
    gender          CHAR,      -- detailed view only
    age_group       TEXT,      -- detailed view only
    product_name    VARCHAR,   -- detailed view only
    product_type    VARCHAR,   -- detailed view only
    status          VARCHAR,   -- detailed view only
    unit_price      NUMERIC,   -- detailed view only
    total_quantity  NUMERIC,
    total_amount    NUMERIC,
    order_count     BIGINT,
    customer_count  BIGINT,
    avg_order_value NUMERIC
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_group_by VARCHAR := COALESCE(p_group_by, 'none');
    v_sort_by  VARCHAR := COALESCE(p_sort_by, 'latest_date');
BEGIN
    -- 1. Validate the filter values
    IF p_start_date IS NOT NULL AND p_end_date IS NOT NULL AND p_start_date > p_end_date THEN
        RAISE EXCEPTION 'Start date cannot be after end date.';
    END IF;

    IF p_gender IS NOT NULL AND p_gender NOT IN ('M', 'F') THEN
        RAISE EXCEPTION 'Gender must be M or F.';
    END IF;

    IF p_status IS NOT NULL AND p_status NOT IN ('COMPLETED', 'PACKING', 'CANCELLED') THEN
        RAISE EXCEPTION 'Status must be COMPLETED, PACKING or CANCELLED.';
    END IF;

    IF p_age_group IS NOT NULL AND p_age_group NOT IN ('Under 25', '25-34', '35-44', '45 and above') THEN
        RAISE EXCEPTION 'Age group must be one of: Under 25, 25-34, 35-44, 45 and above.';
    END IF;

    IF v_group_by NOT IN ('none', 'product', 'product_type', 'member', 'gender', 'age_group', 'month', 'status') THEN
        RAISE EXCEPTION 'Invalid group by option: %.', v_group_by;
    END IF;

    IF v_sort_by NOT IN ('latest_date', 'total_amount', 'order_count', 'quantity', 'name') THEN
        RAISE EXCEPTION 'Invalid sort option: %.', v_sort_by;
    END IF;

    -- 2. Join, filter, group and sort
    RETURN QUERY
    WITH base AS (
        -- One row per order line, joined across the four tables
        SELECT soi.id                       AS line_id,
               so.id                        AS so_id,
               so.order_datetime            AS so_datetime,
               so.status                    AS so_status,
               m.id                         AS m_id,
               m.username                   AS m_username,
               m.gender                     AS m_gender,
               CASE
                   WHEN DATE_PART('year', AGE(CURRENT_DATE, m.dob)) < 25 THEN 'Under 25'
                   WHEN DATE_PART('year', AGE(CURRENT_DATE, m.dob)) < 35 THEN '25-34'
                   WHEN DATE_PART('year', AGE(CURRENT_DATE, m.dob)) < 45 THEN '35-44'
                   ELSE '45 and above'
               END                          AS m_age_group,
               p.name                       AS p_name,
               p.product_type               AS p_type,
               p.unit_price                 AS p_price,
               soi.quantity                 AS qty,
               soi.quantity * p.unit_price  AS line_total
        FROM public.sale_order so
        JOIN public.member m            ON m.id = so.member_id
        JOIN public.sale_order_item soi ON soi.sale_order_id = so.id
        JOIN public.product p           ON p.id = soi.product_id
    ),
    filtered AS (
        -- Apply the filters; a NULL filter means "don't filter on this"
        SELECT b.*,
               CASE v_group_by
                   WHEN 'none'         THEN b.line_id::TEXT
                   WHEN 'product'      THEN b.p_name
                   WHEN 'product_type' THEN b.p_type
                   WHEN 'member'       THEN b.m_username
                   WHEN 'gender'       THEN CASE b.m_gender WHEN 'M' THEN 'Male' ELSE 'Female' END
                   WHEN 'age_group'    THEN b.m_age_group
                   WHEN 'month'        THEN TO_CHAR(b.so_datetime, 'YYYY-MM')
                   WHEN 'status'       THEN b.so_status
               END AS group_key
        FROM base b
        WHERE (p_start_date   IS NULL OR b.so_datetime >= p_start_date)
          AND (p_end_date     IS NULL OR b.so_datetime <  p_end_date + 1)   -- end date inclusive
          AND (p_gender       IS NULL OR b.m_gender    = p_gender)
          AND (p_product_type IS NULL OR b.p_type      = p_product_type)
          AND (p_status       IS NULL OR b.so_status   = p_status)
          AND (p_age_group    IS NULL OR b.m_age_group = p_age_group)
    ),
    grouped AS (
        -- GROUPING SETS: one row per group_key, plus () = one grand-total row
        SELECT GROUPING(f.group_key) = 1                          AS g_total,
               f.group_key                                        AS g_key,
               MAX(f.m_username)                                  AS g_username,
               MAX(f.so_id)                                       AS g_order_id,
               MAX(f.so_datetime)                                 AS g_latest,
               MAX(f.m_gender)                                    AS g_gender,
               MAX(f.m_age_group)                                 AS g_age_group,
               MAX(f.p_name)                                      AS g_product,
               MAX(f.p_type)                                      AS g_type,
               MAX(f.so_status)                                   AS g_status,
               MAX(f.p_price)                                     AS g_price,
               SUM(f.qty)                                         AS g_qty,
               SUM(f.line_total)                                  AS g_amount,
               COUNT(DISTINCT f.so_id)                            AS g_orders,
               COUNT(DISTINCT f.m_id)                             AS g_customers,
               ROUND(SUM(f.line_total) / COUNT(DISTINCT f.so_id), 2) AS g_avg
        FROM filtered f
        GROUP BY GROUPING SETS ((f.group_key), ())
    )
    SELECT g.g_total,
           CASE WHEN g.g_total THEN 'All'
                WHEN v_group_by = 'none' THEN g.g_username::TEXT
                ELSE g.g_key END,
           -- Detail columns only make sense when each row is a single order line
           CASE WHEN v_group_by = 'none' AND NOT g.g_total THEN g.g_order_id  END,
           g.g_latest,
           CASE WHEN v_group_by = 'none' AND NOT g.g_total THEN g.g_username::VARCHAR  END,
           CASE WHEN v_group_by = 'none' AND NOT g.g_total THEN g.g_gender::CHAR    END,
           CASE WHEN v_group_by = 'none' AND NOT g.g_total THEN g.g_age_group END,
           CASE WHEN v_group_by = 'none' AND NOT g.g_total THEN g.g_product::VARCHAR   END,
           CASE WHEN v_group_by = 'none' AND NOT g.g_total THEN g.g_type::VARCHAR      END,
           CASE WHEN v_group_by = 'none' AND NOT g.g_total THEN g.g_status::VARCHAR    END,
           CASE WHEN v_group_by = 'none' AND NOT g.g_total THEN g.g_price     END,
           g.g_qty,
           g.g_amount,
           g.g_orders,
           g.g_customers,
           g.g_avg
    FROM grouped g
    -- The grand-total row only exists if something matched the filters
    WHERE NOT (g.g_total AND g.g_orders = 0)
    ORDER BY
        g.g_total DESC,                                                       -- total row first
        CASE WHEN v_sort_by = 'latest_date'  THEN g.g_latest END DESC NULLS LAST,
        CASE WHEN v_sort_by = 'total_amount' THEN g.g_amount END DESC NULLS LAST,
        CASE WHEN v_sort_by = 'order_count'  THEN g.g_orders END DESC NULLS LAST,
        CASE WHEN v_sort_by = 'quantity'     THEN g.g_qty    END DESC NULLS LAST,
        CASE WHEN v_sort_by = 'name' AND v_group_by = 'none' THEN g.g_username::TEXT
             WHEN v_sort_by = 'name' THEN g.g_key END ASC NULLS LAST,
        g.g_latest DESC, g.g_key;
END;
$$;
