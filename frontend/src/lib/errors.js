export const serverErrorMessage = (error, fallback) => {
  const errors = error.response?.data?.errors;
  if (Array.isArray(errors) && errors.length > 0) return errors.join(', ');

  return error.response?.data?.error || fallback;
};
