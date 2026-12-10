import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:forge_core/forge_core.dart';
import 'package:go_router/go_router.dart';

import '../../shell/admin_panel.dart';
import '../users_setup.dart';
import 'user_page.dart';
import 'users_cubit.dart';
import 'users_page.dart';

/// The menu's Users section under [group]. Needs `UserAdminModule`.
AdminSection usersSection({String? group}) => AdminSection(
  group: group,
  label: 'Users',
  path: UsersRoutes.users,
  // The list lives while a user's page is open, so the sign-ups loaded
  // survive a trip to one.
  route: ShellRoute(
    builder: (_, _, child) =>
        BlocProvider(create: (_) => sl<UsersCubit>()..load(), child: child),
    routes: [
      GoRoute(
        path: UsersRoutes.users,
        builder: (_, _) => UsersPage(
          activity: sl<UsersSetup>().activity,
          premium: sl<UsersSetup>().premium,
        ),
        routes: [
          GoRoute(
            path: ':uid',
            builder: (_, state) => UserPage(
              key: ValueKey(state.pathParameters['uid']),
              uid: state.pathParameters['uid']!,
              activity: sl<UsersSetup>().activity,
              premium: sl<UsersSetup>().premium,
            ),
          ),
        ],
      ),
    ],
  ),
);
