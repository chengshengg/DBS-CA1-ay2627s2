const commentModel = require("../models/commentModel");
const { sendDbError, blankToNull } = require("../utils/dbError");

const createComment = async (req, res) => {
  const { reviewId, parentCommentId, commentText } = req.body;
  try {
    const comment = await commentModel.createComment(
      req.user.id, blankToNull(reviewId), blankToNull(parentCommentId), commentText
    );
    res.status(201).json({ success: true, message: "Comment posted.", comment });
  } catch (err) {
    sendDbError(res, err);
  }
};

const getComments = async (req, res) => {
  try {
    const comments = await commentModel.getComments(req.params.reviewId);
    res.json({ success: true, comments });
  } catch (err) {
    sendDbError(res, err);
  }
};

const deleteComment = async (req, res) => {
  const { commentId } = req.body;
  try {
    const result = await commentModel.deleteComment(req.user.id, blankToNull(commentId));
    res.json({ success: true, message: "Comment deleted.", ...result });
  } catch (err) {
    sendDbError(res, err);
  }
};

module.exports = { createComment, getComments, deleteComment };
