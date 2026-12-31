// Create a new review. All validation (rating range, purchase check,
// duplicate review, etc.) is done by the create_review database function;
// this page just sends the form and shows the result.

document.addEventListener("DOMContentLoaded", () => {
  if (!requireLogin()) return;

  // Pre-fill the product chosen on the products page ("Write a Review")
  const productId = localStorage.getItem("selectedProductId");
  const productName = localStorage.getItem("selectedProductName");
  if (productId) {
    document.getElementById("productId").value = productId;
    if (productName) {
      document.getElementById("formTitle").textContent = `Create Review for ${productName}`;
    }
  }
  // If the user types a different product id, the name no longer applies
  document.getElementById("productId").addEventListener("input", () => {
    document.getElementById("formTitle").textContent = "Create Review";
  });

  document.getElementById("createReviewForm").addEventListener("submit", createReview);
});

async function createReview(e) {
  e.preventDefault();
  const button = e.target.querySelector("button[type='submit']");
  button.disabled = true;

  const { ok, data } = await apiRequest("/api/review/create", "POST", {
    productId: document.getElementById("productId").value,
    rating: document.getElementById("rating").value,
    reviewText: document.getElementById("reviewText").value,
  });

  if (ok) {
    showMessage("message", `Review ${data.review.id} created! Redirecting to your reviews...`, "success");
    localStorage.removeItem("selectedProductId");
    localStorage.removeItem("selectedProductName");
    setTimeout(() => (window.location.href = "/review/retrieve/all"), 1500);
  } else {
    showMessage("message", data.message, "error");
    button.disabled = false;
  }
}
