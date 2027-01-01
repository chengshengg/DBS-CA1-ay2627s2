const adminModel = require("../models/adminModel");
const { sendDbError, blankToNull } = require("../utils/dbError");

const getSaleOrderSummary = async (req, res) => {
  const q = req.query;
  try {
    const rows = await adminModel.getSaleOrderSummary({
      startDate: blankToNull(q.startDate),
      endDate: blankToNull(q.endDate),
      gender: blankToNull(q.gender),
      productType: blankToNull(q.productType),
      status: blankToNull(q.status),
      ageGroup: blankToNull(q.ageGroup),
      groupBy: blankToNull(q.groupBy),
      sortBy: blankToNull(q.sortBy),
    });
    // The function returns the grand-total row first (isTotal = true)
    const totals = rows.find((r) => r.isTotal) || null;
    const data = rows.filter((r) => !r.isTotal);
    res.json({ success: true, totals, data });
  } catch (err) {
    sendDbError(res, err);
  }
};

module.exports = { getSaleOrderSummary };
