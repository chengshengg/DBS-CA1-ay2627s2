// Turns an error raised by a database function into an HTTP response.
// The SQL functions do the validation; this only picks the status code
// and passes the function's message through to the page.
const STATUS_BY_CODE = {
  P0001: 400, // validation error (RAISE EXCEPTION default)
  P0002: 404, // record not found
  "42501": 403, // not allowed (access control)
  "22P02": 400, // value of the wrong type, e.g. "abc" for an id
  "22003": 400, // number out of range
  "22007": 400, // badly formatted date
  "22008": 400, // date out of range
  "23505": 409, // unique constraint
  "23514": 400, // check constraint
};

const sendDbError = (res, err) => {
  const status = STATUS_BY_CODE[err.code];
  if (!status) {
    console.error(err);
    return res.status(500).json({ success: false, message: "Server error." });
  }
  const message =
    ["22P02", "22003", "22007", "22008"].includes(err.code)
      ? "Invalid input. Please check the values you entered."
      : err.message;
  res.status(status).json({ success: false, message });
};

// Blank form fields arrive as "" - send them to the database as NULL
// so the function's own "is required" checks report them.
const blankToNull = (value) =>
  value === undefined || (typeof value === "string" && value.trim() === "") ? null : value;

module.exports = { sendDbError, blankToNull };
