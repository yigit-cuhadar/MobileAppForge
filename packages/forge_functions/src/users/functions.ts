import { defineSecret } from "firebase-functions/params";
import { CallableRequest, onCall } from "firebase-functions/v2/https";

import { RevenueCatProject } from "../revenuecat";
import { UsersData, liveUsersDeps } from "./directory";
import { revenueCatGrants } from "../revenuecat_customers";
import {
  UsersDeps,
  deleteUser,
  findUser,
  getUser,
  grantPremium,
  listUsers,
  revokePremium,
  setAdmin,
  syncPremium,
} from "./users";

export interface AdminUsersConfig extends UsersData {
  region: string;
  /**
   * The app's RevenueCat project. Without it no secret is needed, a user's
   * page has no RevenueCat customer, and the app exports none of
   * adminGrantPremiumFunction, adminRevokePremiumFunction and
   * adminSyncPremiumFunction, which refuse.
   */
  revenueCat?: RevenueCatProject;
}

/** An admin callable of the Users pages, on [UsersDeps] made per call. */
const usersCallable = <T>(
  config: AdminUsersConfig,
  run: (auth: CallableRequest["auth"], data: unknown, deps: UsersDeps) => T,
) => {
  const revenueCat = config.revenueCat;
  if (revenueCat === undefined) {
    return onCall({ region: config.region }, (request) =>
      run(request.auth, request.data, liveUsersDeps(config, null)),
    );
  }
  const apiKey = defineSecret(revenueCat.apiKeySecret);
  return onCall({ region: config.region, secrets: [apiKey] }, (request) =>
    run(
      request.auth,
      request.data,
      liveUsersDeps(
        config,
        revenueCatGrants(revenueCat, apiKey.value(), fetch),
      ),
    ),
  );
};

/** A page of the latest sign-ups, newest first. Admins only. */
export const adminListUsersFunction = (config: AdminUsersConfig) =>
  usersCallable(config, listUsers);

/** The uid of the user with an email or uid. Admins only. */
export const adminFindUserFunction = (config: AdminUsersConfig) =>
  usersCallable(config, findUser);

/** Everything a user's page shows. Admins only. */
export const adminGetUserFunction = (config: AdminUsersConfig) =>
  usersCallable(config, getUser);

/** Grants promotional Premium in RevenueCat. Admins only. */
export const adminGrantPremiumFunction = (config: AdminUsersConfig) =>
  usersCallable(config, grantPremium);

/** Ends promotional Premium in RevenueCat. Admins only. */
export const adminRevokePremiumFunction = (config: AdminUsersConfig) =>
  usersCallable(config, revokePremium);

/** Rewrites a user's `entitlements` record from RevenueCat. Admins only. */
export const adminSyncPremiumFunction = (config: AdminUsersConfig) =>
  usersCallable(config, syncPremium);

/** Grants or revokes the `admin` claim. Admins only. */
export const adminSetAdminFunction = (config: AdminUsersConfig) =>
  usersCallable(config, setAdmin);

/** Deletes an account and all of its data. Admins only. */
export const adminDeleteUserFunction = (config: AdminUsersConfig) =>
  usersCallable(config, deleteUser);
