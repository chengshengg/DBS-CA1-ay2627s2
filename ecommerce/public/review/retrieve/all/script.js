// List all reviews written by the logged-in member (get_reviews).

document.addEventListener("DOMContentLoaded", () => {
  if (!requireLogin()) return;
  loadMyReviews();
});

async function loadMyReviews() {
  const list = document.getElementById("reviewList");
  const { ok, data } = await apiRequest("/api/review/retrieve/all");

  if (!ok) {
    list.textContent = "";
    showMessage("message", data.message, "error");
    return;
  }

  if (data.reviews.length === 0) {
    list.innerHTML = `<p>You have not written any reviews yet.
      <a href="/product/retrieve">Browse products</a> to review something you have bought.</p>`;
    return;
  }

  list.innerHTML = data.reviews.map((r) => `
    <div class="review-card">
      <h3>Review ID: ${r.reviewId}</h3>
      <p><span class="label">Product Name:</span>
         <a href="/product/retrieve?id=${r.productId}">${escapeHtml(r.productName)}</a></p>
      <p><span class="label">Rating:</span> ${renderStars(r.rating)}</p>
      <p><span class="label">Review Text:</span> ${escapeHtml(r.reviewText)}</p>
      <p><span class="label">Last Updated:</span> ${formatDateTime(r.updatedAt)}</p>
      <div class="review-actions">
        <button class="btn btn-secondary" onclick="window.location.href='/review/update?reviewId=${r.reviewId}'">Update</button>
        <button class="btn btn-danger" onclick="window.location.href='/review/delete?reviewId=${r.reviewId}'">Delete</button>
      </div>
    </div>`).join("");
}
