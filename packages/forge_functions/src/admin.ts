import { CallableRequest, HttpsError } from "firebase-functions/v2/https";

/** `details.reason` when the caller lacks the `admin` claim. */
export const NOT_ADMIN = "not-admin";

/** Refuses a caller without the `admin` custom claim. */
export const requireAdmin = (auth: CallableRequest["auth"]) => {
  if (!auth) throw new HttpsError("unauthenticated", "Sign in first.");
  if (auth.token.admin !== true) {
    throw new HttpsError("permission-denied", "Admins only.", {
      reason: NOT_ADMIN,
    });
  }
};
