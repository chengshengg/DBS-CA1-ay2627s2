// Products page.
//   /product/retrieve        -> list of all products
//   /product/retrieve?id=5   -> single product with its reviews and comments

let allProducts = [];
let currentReviews = {}; // reviewId -> review, for the product being viewed

document.addEventListener("DOMContentLoaded", () => {
  if (!requireLogin()) return;

  const productId = new URLSearchParams(window.location.search).get("id");
  if (productId) {
    document.getElementById("productListView").classList.add("hidden");
    loadProductDetail(productId);
  } else {
    loadProducts();
  }
});

function myMemberId() {
  return Number(localStorage.getItem("memberId"));
}

function showError(msg) {
  showMessage("message", msg, "error");
}

// =============================================================
// Product list
// =============================================================
async function loadProducts() {
  const { ok, data } = await apiRequest("/api/product/retrieve/all");
  if (ok) {
    allProducts = data.products;
    renderProducts(allProducts);
  } else {
    showError(data.message || "Failed to load products. Please try again.");
  }
}

function renderProducts(products) {
  const grid = document.getElementById("productGrid");
  const countEl = document.getElementById("productCount");

  countEl.textContent = `Showing ${products.length} product${products.length !== 1 ? "s" : ""}`;

  if (products.length === 0) {
    grid.innerHTML = `
      <div class="no-results">
        <div class="no-results-icon">🔍</div>
        <h3>No products found</h3>
        <p>Try adjusting your search or filter.</p>
      </div>`;
    return;
  }

  grid.innerHTML = products.map((p) => {
    const stockClass = p.stockQuantity === 0 ? "out" : p.stockQuantity < 20 ? "low" : "";
    const stockLabel = p.stockQuantity === 0 ? "Out of Stock" : `${p.stockQuantity} in stock`;
    return `
      <div class="product-card">
        <div class="product-image-wrapper">
          <div class="product-image-placeholder">🍶</div>
          <span class="product-type-badge">${p.productType || "Bottle"}</span>
        </div>
        <div class="product-body">
          <div class="product-name">${p.name}</div>
          <div class="product-description">${p.description || "No description available."}</div>
          <div class="product-country">🌏 Made in ${p.country || "N/A"}</div>
          <div class="product-meta">
            <span class="product-price">S$${parseFloat(p.unitPrice).toFixed(2)}</span>
            <span class="product-stock ${stockClass}">${stockLabel}</span>
          </div>
          <button class="btn-review" onclick="goToReview(${p.id}, '${encodeURIComponent(p.name)}')">
            ✍️ Write a Review
          </button>
          <button class="btn-view" onclick="window.location.href='/product/retrieve?id=${p.id}'">
            💬 View Reviews
          </button>
        </div>
      </div>`;
  }).join("");
}

function filterProducts() {
  const search = document.getElementById("searchInput").value.toLowerCase();
  const category = document.getElementById("categoryFilter").value;
  const sort = document.getElementById("sortFilter").value;

  let filtered = allProducts.filter((p) => {
    const matchSearch =
      p.name.toLowerCase().includes(search) ||
      (p.description && p.description.toLowerCase().includes(search));
    const matchCategory = !category || p.productType === category;
    return matchSearch && matchCategory;
  });

  if (sort === "price-asc") filtered.sort((a, b) => a.unitPrice - b.unitPrice);
  else if (sort === "price-desc") filtered.sort((a, b) => b.unitPrice - a.unitPrice);
  else if (sort === "name-asc") filtered.sort((a, b) => a.name.localeCompare(b.name));

  renderProducts(filtered);
}

function goToReview(productId, productName) {
  localStorage.setItem("selectedProductId", productId);
  localStorage.setItem("selectedProductName", decodeURIComponent(productName));
  window.location.href = "/review/create";
}

// =============================================================
// Single product with reviews and comments
// =============================================================
async function loadProductDetail(productId) {
  const { ok, data } = await apiRequest(`/api/product/retrieve/${encodeURIComponent(productId)}`);
  if (!ok) {
    showError(data.message || "Failed to load product.");
    return;
  }

  const p = data.product;
  currentReviews = {};
  data.reviews.forEach((r) => (currentReviews[r.id] = r));

  const detail = document.getElementById("productDetail");
  detail.classList.remove("hidden");
  detail.innerHTML = `
    <a href="/product/retrieve" class="back-link">← Back to all products</a>
    <div class="detail-card">
      <h2>Retrieve Single Product</h2>
      <table class="product-table">
        <tr><th>Name</th><th>Description</th><th>Unit Price</th><th>Country</th>
            <th>Product Type</th><th>Image</th><th>Manufactured On</th></tr>
        <tr>
          <td>${escapeHtml(p.name)}</td>
          <td>${escapeHtml(p.description)}</td>
          <td>S$${parseFloat(p.unitPrice).toFixed(2)}</td>
          <td>${escapeHtml(p.country)}</td>
          <td>${escapeHtml(p.productType)}</td>
          <td style="font-size:2rem;text-align:center">🍶</td>
          <td>${p.manufacturedOn ? formatDateTime(p.manufacturedOn) : "-"}</td>
        </tr>
      </table>
    </div>

    <div class="reviews-section">
      <h2>Reviews For This Product</h2>
      ${data.reviews.length === 0
        ? `<p style="text-align:center;color:#777">No reviews yet.</p>`
        : data.reviews.map(renderReview).join("")}
    </div>`;
}

function renderReview(review) {
  return `
    <div class="product-review">
      <p><span class="label">Member Username:</span> <strong>${escapeHtml(review.memberUsername)}</strong></p>
      <p><span class="label">Rating:</span> ${renderStars(review.rating)}</p>
      <p><span class="label">Review Text:</span> ${escapeHtml(review.reviewText)}</p>
      <p><span class="label">Last Updated:</span> ${formatDateTime(review.updatedAt)}</p>
      <div class="comments" id="comments-${review.id}">
        ${renderComments(review, review.comments)}
      </div>
      <div id="msg-${review.id}" class="message hidden"></div>
    </div>`;
}

// Comments arrive from get_comments already in display order, each with a
// depth (0 = top-level). Indent each one by its depth to show the nesting.
function renderComments(review, comments) {
  const me = myMemberId();
  const iAmReviewAuthor = me === review.memberId;

  const list = comments.length === 0
    ? `<p class="no-comments">No comments yet.</p>`
    : comments.map((c) => {
        const isMine = c.memberId === me;
        // The DB enforces these rules too; here we just hide buttons that would fail.
        const canReply = !c.isDeleted && !(iAmReviewAuthor && isMine);
        const canDelete = !c.isDeleted && isMine;
        return `
          <div class="comment ${c.isDeleted ? "deleted" : ""}" style="margin-left:${c.depth * 24}px">
            ${c.isDeleted
              ? `<div>[deleted]</div>`
              : `<div class="comment-meta"><strong>${escapeHtml(c.memberUsername)}</strong> · ${formatDateTime(c.createdAt)}</div>
                 <div>${escapeHtml(c.commentText)}</div>`}
            <div class="comment-actions">
              ${canReply ? `<button class="link-btn" onclick="toggleReplyForm(${c.commentId})">Reply</button>` : ""}
              ${canDelete ? `<button class="link-btn danger" onclick="deleteComment(${c.commentId}, ${review.id})">Delete</button>` : ""}
            </div>
            <div class="comment-form hidden" id="reply-form-${c.commentId}">
              <textarea id="reply-text-${c.commentId}" placeholder="Write a reply..."></textarea>
              <button class="btn" onclick="createComment(${review.id}, ${c.commentId})">Reply</button>
            </div>
          </div>`;
      }).join("");

  const newCommentForm = iAmReviewAuthor
    ? `<p class="author-note">This is your review. You can reply to comments from other members above.</p>`
    : `<div class="comment-form">
         <textarea id="comment-text-${review.id}" placeholder="Add a comment..."></textarea>
         <button class="btn" onclick="createComment(${review.id})">Comment</button>
       </div>`;

  return `<h4>Comments (${comments.filter((c) => !c.isDeleted).length})</h4>${list}${newCommentForm}`;
}

function toggleReplyForm(commentId) {
  const form = document.getElementById(`reply-form-${commentId}`);
  form.classList.toggle("hidden");
  if (!form.classList.contains("hidden")) document.getElementById(`reply-text-${commentId}`).focus();
}

// Reload one review's comments (get_comments) after a change
async function refreshComments(reviewId) {
  const { ok, data } = await apiRequest(`/api/comment/retrieve/${reviewId}`);
  if (ok) {
    document.getElementById(`comments-${reviewId}`).innerHTML =
      renderComments(currentReviews[reviewId], data.comments);
  }
}

// =============================================================
// Create a comment (parentCommentId = null) or a reply to a comment
// =============================================================
async function createComment(reviewId, parentCommentId = null) {
  const textBox = parentCommentId
    ? document.getElementById(`reply-text-${parentCommentId}`)
    : document.getElementById(`comment-text-${reviewId}`);

  const { ok, data } = await apiRequest("/api/comment/create", "POST", {
    reviewId,
    parentCommentId,
    commentText: textBox.value,
  });

  if (ok) {
    showMessage(`msg-${reviewId}`, parentCommentId ? "Reply posted." : "Comment posted.", "success");
    await refreshComments(reviewId);
  } else {
    showMessage(`msg-${reviewId}`, data.message, "error");
  }
}

// =============================================================
// Delete one of your own comments
// =============================================================
async function deleteComment(commentId, reviewId) {
  if (!confirm("Delete this comment?")) return;

  const { ok, data } = await apiRequest("/api/comment/delete", "DELETE", { commentId });

  if (ok) {
    const note = data.deleteType === "SOFT"
      ? "Comment deleted. It shows as [deleted] so the replies under it are kept."
      : "Comment deleted.";
    showMessage(`msg-${reviewId}`, note, "success");
    await refreshComments(reviewId);
  } else {
    showMessage(`msg-${reviewId}`, data.message, "error");
  }
}
