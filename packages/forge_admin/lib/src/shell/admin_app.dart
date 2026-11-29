import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_ui/forge_ui.dart';

import '../access/presentation/access_cubit.dart';
import 'admin_panel.dart';
import 'env_banner.dart';

/// The panel's app: [panel] behind its access gate, under the banner
/// naming the Firebase project. Needs `AdminAccessModule`.
class AdminApp extends StatefulWidget {
  const AdminApp({
    super.key,
    required this.env,
    required this.projectId,
    required this.panel,
  });

  final AppEnv env;
  final String projectId;
  final AdminPanel panel;

  @override
  State<AdminApp> createState() => _AdminAppState();
}

class _AdminAppState extends State<AdminApp> {
  late final _router = buildAdminRouter(sl<AccessCubit>(), widget.panel);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepositoryProvider.value(
      // The panel, for the pages that name the app.
      value: widget.panel,
      child: BlocProvider.value(
        value: sl<AccessCubit>(),
        child: MaterialApp.router(
          title: '${widget.panel.name} admin (${widget.projectId})',
          theme: ForgeTheme.light(),
          darkTheme: ForgeTheme.dark(),
          routerConfig: _router,
          builder: (context, child) => Column(
            children: [
              EnvBanner(env: widget.env, projectId: widget.projectId),
              Expanded(child: child!),
            ],
          ),
        ),
      ),
    );
  }
}
