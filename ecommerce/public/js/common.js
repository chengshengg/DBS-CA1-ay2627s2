// Helpers shared by the review and product pages.

// Send the user to the login page if they are not logged in.
function requireLogin() {
  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return null;
  }
  const navUsername = document.getElementById("navUsername");
  if (navUsername) navUsername.textContent = localStorage.getItem("username") || "User";
  return token;
}

// Call an API route with the login token. Returns { ok, data }.
async function apiRequest(url, method = "GET", body) {
  const options = {
    method,
    headers: { Authorization: `Bearer ${localStorage.getItem("token")}` },
  };
  if (body !== undefined) {
    options.headers["Content-Type"] = "application/json";
    options.body = JSON.stringify(body);
  }
  try {
    const res = await fetch(url, options);
    if (res.status === 401) {
      logout();
      return { ok: false, data: { message: "Please log in again." } };
    }
    const data = await res.json();
    return { ok: res.ok && data.success, data };
  } catch (err) {
    return { ok: false, data: { message: "Cannot connect to server. Is the app running?" } };
  }
}

function showMessage(elementOrId, text, type) {
  const el = typeof elementOrId === "string" ? document.getElementById(elementOrId) : elementOrId;
  el.textContent = text;
  el.className = `message ${type}`;
}

// Stop user-written text being treated as HTML.
function escapeHtml(text) {
  const div = document.createElement("div");
  div.textContent = text ?? "";
  return div.innerHTML;
}

function renderStars(rating) {
  return `<span class="stars" title="${rating} out of 5">${"★".repeat(rating)}<span class="stars-empty">${"★".repeat(5 - rating)}</span></span>`;
}

function formatDateTime(value) {
  return new Date(value).toLocaleString();
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}
