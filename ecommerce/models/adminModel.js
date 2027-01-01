const { query } = require("../config/database");

// All joining, filtering, grouping and sorting happens in get_sale_order_summary.
const getSaleOrderSummary = async (filters) => {
  const result = await query(
    `SELECT * FROM public.get_sale_order_summary(
       p_start_date   => $1,
       p_end_date     => $2,
       p_gender       => $3,
       p_product_type => $4,
       p_status       => $5,
       p_age_group    => $6,
       p_group_by     => $7,
       p_sort_by      => $8)`,
    [
      filters.startDate, filters.endDate, filters.gender, filters.productType,
      filters.status, filters.ageGroup, filters.groupBy, filters.sortBy,
    ]
  );
  return result.rows;
};

module.exports = { getSaleOrderSummary };
