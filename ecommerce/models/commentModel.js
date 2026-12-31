const { query } = require("../config/database");

const createComment = async (memberId, reviewId, parentCommentId, commentText) => {
  const result = await query(
    "SELECT * FROM public.create_comment($1, $2, $3, $4)",
    [memberId, reviewId, parentCommentId, commentText]
  );
  return result.rows[0];
};

const getComments = async (reviewId) => {
  const result = await query("SELECT * FROM public.get_comments($1)", [reviewId]);
  return result.rows;
};

const deleteComment = async (memberId, commentId) => {
  const result = await query(
    "SELECT * FROM public.delete_comment($1, $2)",
    [memberId, commentId]
  );
  return result.rows[0];
};

module.exports = { createComment, getComments, deleteComment };
