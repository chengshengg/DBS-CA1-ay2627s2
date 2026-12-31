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
