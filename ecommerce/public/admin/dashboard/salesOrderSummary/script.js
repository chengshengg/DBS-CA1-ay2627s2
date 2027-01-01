// Admin dashboard: Sales Order Summary.
// All filtering, grouping, sorting and totals are done by the database
// function get_sale_order_summary. This page only sends the chosen options
// and displays what comes back.

let lastRows = [];    // rows from the last search (used by Export CSV)
let lastColumns = []; // columns shown for the last search

document.addEventListener("DOMContentLoaded", () => {
  const token = localStorage.getItem("token");
  const role = localStorage.getItem("role");

  // Redirect non-admins away (the API also checks this with verifyAdmin)
  if (!token || parseInt(role) !== 1) {
    window.location.href = "/auth/login";
    return;
  }

  const username = localStorage.getItem("username") || "Admin";
  document.getElementById("navUsername").textContent = username;

  loadSummary();
});

function formatDate(date) {
  return date.toISOString().split("T")[0];
}

// ---------- formatting helpers ----------
const money = (v) => (v === null || v === undefined ? "–" : `S$${parseFloat(v).toFixed(2)}`);
const shortDate = (v) =>
  v ? new Date(v).toLocaleDateString("en-SG", { day: "2-digit", month: "short", year: "numeric" }) : "–";
const genderName = (g) => (g === "M" ? "Male" : g === "F" ? "Female" : "–");
const num = (v) => (v === null || v === undefined ? "–" : Number(v).toString());

function escapeHtml(text) {
  const div = document.createElement("div");
  div.textContent = text ?? "";
  return div.innerHTML;
}

function statusBadge(status) {
  const cls = { COMPLETED: "status-completed", PACKING: "status-packing", CANCELLED: "status-cancelled" }[status] || "";
  return `<span class="status-badge ${cls}">${escapeHtml(status)}</span>`;
}

// ---------- which columns to show for each "Group By" option ----------
// text: value used in the table and the CSV; html (optional): styled version for the table
const GROUP_LABELS = {
  product: "Product Name",
  product_type: "Category",
  member: "Customer Name",
  gender: "Gender",
  age_group: "Age Group",
  month: "Month",
  status: "Status",
};

function columnsFor(groupBy) {
  if (groupBy === "none") {
    return [
      { header: "Order ID", text: (r) => `#${r.orderId}`, html: (r) => `<strong>#${r.orderId}</strong>` },
      { header: "Order Date", text: (r) => shortDate(r.orderDate) },
      { header: "Customer Name", text: (r) => r.customerName },
      { header: "Gender", text: (r) => genderName(r.gender) },
      { header: "Age Group", text: (r) => r.ageGroup },
      { header: "Product Name", text: (r) => r.productName },
      { header: "Category", text: (r) => r.productType,
        html: (r) => `<span class="status-badge" style="background:#e8f4fd;color:#1b6ca8;">${escapeHtml(r.productType)}</span>` },
      { header: "Qty", text: (r) => num(r.totalQuantity) },
      { header: "Unit Price", text: (r) => money(r.unitPrice) },
      { header: "Total Amount", text: (r) => money(r.totalAmount), html: (r) => `<strong>${money(r.totalAmount)}</strong>` },
      { header: "Status", text: (r) => r.status, html: (r) => statusBadge(r.status) },
    ];
  }
  return [
    { header: GROUP_LABELS[groupBy], text: (r) => r.groupLabel,
      html: (r) => (groupBy === "status" ? statusBadge(r.groupLabel) : `<strong>${escapeHtml(r.groupLabel)}</strong>`) },
    { header: "Orders", text: (r) => num(r.orderCount) },
    { header: "Customers", text: (r) => num(r.customerCount) },
    { header: "Qty Sold", text: (r) => num(r.totalQuantity) },
    { header: "Total Amount", text: (r) => money(r.totalAmount), html: (r) => `<strong>${money(r.totalAmount)}</strong>` },
    { header: "Avg Order Value", text: (r) => money(r.avgOrderValue) },
    { header: "Latest Order", text: (r) => shortDate(r.orderDate) },
  ];
}

// =============================================================
// Load the summary from the API using the chosen filters
// =============================================================
async function loadSummary() {
  const token = localStorage.getItem("token");
  const msgEl = document.getElementById("message");
  msgEl.className = "message hidden";

  const groupBy = document.getElementById("groupBy").value;
  const params = new URLSearchParams({
    startDate: document.getElementById("startDate").value,
    endDate: document.getElementById("endDate").value,
    productType: document.getElementById("productCategory").value,
    gender: document.getElementById("genderFilter").value,
    status: document.getElementById("statusFilter").value,
    ageGroup: document.getElementById("ageGroupFilter").value,
    groupBy,
    sortBy: document.getElementById("sortBy").value,
  });

  showLoadingRows();

  try {
    const res = await fetch(`/api/admin/dashboard/salesOrderSummary?${params}`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    const data = await res.json();

    if (data.success) {
      renderTable(data.data, groupBy);
      updateStatCards(data.totals);
    } else {
      // Validation messages come straight from the database function
      showMessage(msgEl, data.message || "Failed to load data.", "error");
      clearTable();
    }
  } catch (err) {
    showMessage(msgEl, "Cannot connect to server. Please try again.", "error");
    clearTable();
  }
}

// =============================================================
// Render the results table (headers depend on the grouping)
// =============================================================
function renderTable(rows, groupBy = "none") {
  const columns = columnsFor(groupBy);
  lastRows = rows;
  lastColumns = columns;

  document.getElementById("summaryTableHead").innerHTML =
    `<tr>${columns.map((c) => `<th>${c.header}</th>`).join("")}</tr>`;

  const tbody = document.getElementById("summaryTableBody");
  document.getElementById("resultCount").textContent =
    `${rows.length} record${rows.length !== 1 ? "s" : ""} found`;

  if (rows.length === 0) {
    tbody.innerHTML = `
      <tr>
        <td colspan="${columns.length}" class="table-placeholder">
          <div class="placeholder-content">
            <div class="placeholder-icon">🔍</div>
            <p>No records match your filter criteria.</p>
          </div>
        </td>
      </tr>`;
    return;
  }

  tbody.innerHTML = rows.map((r) =>
    `<tr>${columns.map((c) => `<td>${c.html ? c.html(r) : escapeHtml(c.text(r))}</td>`).join("")}</tr>`
  ).join("");
}

// =============================================================
// Stat cards use the grand-total row calculated by the database
// =============================================================
function updateStatCards(totals) {
  document.getElementById("statTotalOrders").textContent = totals ? totals.orderCount : 0;
  document.getElementById("statTotalRevenue").textContent = money(totals ? totals.totalAmount : 0);
  document.getElementById("statTotalCustomers").textContent = totals ? totals.customerCount : 0;
  document.getElementById("statAvgOrder").textContent = money(totals ? totals.avgOrderValue : 0);
}

function showLoadingRows() {
  const columnCount = document.querySelectorAll("#summaryTableHead th").length || 10;
  document.getElementById("resultCount").textContent = "Loading...";
  document.getElementById("summaryTableBody").innerHTML = Array(6).fill(0).map(() => `
    <tr class="loading-row">
      ${Array(columnCount).fill(0).map(() => `<td><div class="loading-cell" style="width:${60 + Math.random() * 40}%"></div></td>`).join("")}
    </tr>`).join("");
}

function clearTable() {
  lastRows = [];
  const columnCount = document.querySelectorAll("#summaryTableHead th").length || 10;
  document.getElementById("resultCount").textContent = "No data loaded";
  document.getElementById("summaryTableBody").innerHTML = `
    <tr>
      <td colspan="${columnCount}" class="table-placeholder">
        <div class="placeholder-content">
          <div class="placeholder-icon">📊</div>
          <p>Use the filters above and click <strong>Search</strong> to load data.</p>
        </div>
      </td>
    </tr>`;

  ["statTotalOrders", "statTotalRevenue", "statTotalCustomers", "statAvgOrder"]
    .forEach((id) => { document.getElementById(id).textContent = "–"; });
}

function resetFilters() {
  document.getElementById("startDate").value = "";
  document.getElementById("endDate").value = "";
  document.getElementById("productCategory").value = "";
  document.getElementById("sortBy").value = "latest_date";
  document.getElementById("genderFilter").value = "";
  document.getElementById("statusFilter").value = "";
  document.getElementById("ageGroupFilter").value = "";
  document.getElementById("groupBy").value = "none";
  document.getElementById("message").className = "message hidden";
  loadSummary();
}

// =============================================================
// Export the current results as a CSV file
// =============================================================
function exportCSV() {
  if (lastRows.length === 0) {
    showMessage(document.getElementById("message"), "No data to export. Please search first.", "error");
    return;
  }

  const csvCell = (value) => {
    const text = String(value ?? "");
    return /[",\n]/.test(text) ? `"${text.replace(/"/g, '""')}"` : text;
  };

  const lines = [
    lastColumns.map((c) => csvCell(c.header.toUpperCase())).join(","),
    ...lastRows.map((r) => lastColumns.map((c) => csvCell(c.text(r))).join(",")),
  ];

  // "\uFEFF" lets Excel read the file as UTF-8
  const blob = new Blob(["\uFEFF" + lines.join("\r\n")], { type: "text/csv;charset=utf-8" });
  const link = document.createElement("a");
  link.href = URL.createObjectURL(blob);
  link.download = `sales_order_summary_${formatDate(new Date())}.csv`;
  link.click();
  URL.revokeObjectURL(link.href);
}

function showMessage(el, msg, type) {
  el.textContent = msg;
  el.className = `message ${type}`;
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}
