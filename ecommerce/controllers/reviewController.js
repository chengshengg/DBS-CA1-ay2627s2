const reviewModel = require("../models/reviewModel");
const { sendDbError, blankToNull } = require("../utils/dbError");

// The logged-in member's id always comes from the verified token (req.user),
// never from the request body, so a member cannot act as someone else.

const createReview = async (req, res) => {
  const { productId, rating, reviewText } = req.body;
  try {
    const review = await reviewModel.createReview(
      req.user.id, blankToNull(productId), blankToNull(rating), reviewText
    );
    res.status(201).json({ success: true, message: "Review created.", review });
  } catch (err) {
    sendDbError(res, err);
  }
};

const getReviews = async (req, res) => {
  try {
    const reviews = await reviewModel.getReviews(req.user.id);
    res.json({ success: true, reviews });
  } catch (err) {
    sendDbError(res, err);
  }
};

const updateReview = async (req, res) => {
  const { reviewId, rating, reviewText } = req.body;
  try {
    const review = await reviewModel.updateReview(
      req.user.id, blankToNull(reviewId), blankToNull(rating), reviewText
    );
    res.json({ success: true, message: "Review updated.", review });
  } catch (err) {
    sendDbError(res, err);
  }
};

const deleteReview = async (req, res) => {
  const { reviewId } = req.body;
  try {
    const result = await reviewModel.deleteReview(req.user.id, blankToNull(reviewId));
    res.json({
      success: true,
      message: `Review ${result.reviewId} deleted, along with ${result.commentsDeleted} comment(s).`,
      ...result,
    });
  } catch (err) {
    sendDbError(res, err);
  }
};

module.exports = { createReview, getReviews, updateReview, deleteReview };
