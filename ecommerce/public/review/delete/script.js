// Delete one of the member's reviews and all its comments (delete_review).

document.addEventListener("DOMContentLoaded", () => {
  if (!requireLogin()) return;

  const reviewId = new URLSearchParams(window.location.search).get("reviewId");
  if (reviewId) document.getElementById("reviewId").value = reviewId;

  document.getElementById("deleteReviewForm").addEventListener("submit", deleteReview);
});

async function deleteReview(e) {
  e.preventDefault();
  const reviewId = document.getElementById("reviewId").value;
  if (!confirm(`Delete review ${reviewId}? All comments on it will also be deleted.`)) return;

  const button = e.target.querySelector("button[type='submit']");
  button.disabled = true;

  const { ok, data } = await apiRequest("/api/review/delete", "DELETE", { reviewId });

  if (ok) {
    showMessage("message", `${data.message} Redirecting to your reviews...`, "success");
    setTimeout(() => (window.location.href = "/review/retrieve/all"), 2000);
  } else {
    showMessage("message", data.message, "error");
    button.disabled = false;
  }
}
