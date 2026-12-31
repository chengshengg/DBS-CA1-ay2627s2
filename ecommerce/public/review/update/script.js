// Update one of the member's reviews (update_review).
// The database checks the review exists and belongs to this member.

document.addEventListener("DOMContentLoaded", () => {
  if (!requireLogin()) return;

  const reviewId = new URLSearchParams(window.location.search).get("reviewId");
  if (reviewId) {
    document.getElementById("reviewId").value = reviewId;
    prefillReview(reviewId);
  }
  document.getElementById("updateReviewForm").addEventListener("submit", updateReview);
});

// Fill in the current rating and text so the member can edit them
async function prefillReview(reviewId) {
  const { ok, data } = await apiRequest("/api/review/retrieve/all");
  if (!ok) return;
  const review = data.reviews.find((r) => String(r.reviewId) === String(reviewId));
  if (review) {
    document.getElementById("rating").value = review.rating;
    document.getElementById("reviewText").value = review.reviewText;
  }
}

async function updateReview(e) {
  e.preventDefault();
  const button = e.target.querySelector("button[type='submit']");
  button.disabled = true;

  const { ok, data } = await apiRequest("/api/review/update", "PUT", {
    reviewId: document.getElementById("reviewId").value,
    rating: document.getElementById("rating").value,
    reviewText: document.getElementById("reviewText").value,
  });

  if (ok) {
    showMessage("message", "Review updated! Redirecting to your reviews...", "success");
    setTimeout(() => (window.location.href = "/review/retrieve/all"), 1500);
  } else {
    showMessage("message", data.message, "error");
    button.disabled = false;
  }
}
