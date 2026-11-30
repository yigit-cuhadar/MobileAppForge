import { initializeApp } from "firebase-admin/app";
import { setGlobalOptions } from "firebase-functions/v2";
import { deleteAccountFunction, guestCleanupFunction } from "forge_functions";

import { REGION, deleteAccountConfig, guestCleanupConfig } from "./config";

initializeApp();
setGlobalOptions({ region: REGION });

// One export per function. The shared ones are the forge's, configured in
// `config.ts`; the app's own go in files of their own.
export const deleteAccount = deleteAccountFunction(deleteAccountConfig);
export const guestCleanupNightly = guestCleanupFunction(guestCleanupConfig);
