import 'package:flutter/material.dart';
import 'dart:async';
import 'package:sistema_triage/features/paramedico/data/offline/paramedico_offline_runtime.dart';
import 'package:flutter/services.dart';
import 'package:sistema_triage/core/config/load_supabase_runtime.dart';
import 'package:sistema_triage/core/config/supabase_env.dart';
import 'package:sistema_triage/core/connectivity/app_connectivity_notifier.dart';
import 'package:sistema_triage/core/router/app_router.dart';
import 'package:sistema_triage/core/session/auth_gate.dart';
import 'package:sistema_triage/core/theme/app_theme.dart';
import 'package:sistema_triage/core/theme/triage_role_theme.dart';
import 'package:sistema_triage/features/auth/domain/user_role.dart';
import 'package:sistema_triage/features/medico/data/offline/medico_offline_runtime.dart';
import 'package:sistema_triage/shared/widgets/offline_connection_banner.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await loadSupabaseRuntimeAsset();

  if (SupabaseEnv.isConfigured) {
    await Supabase.initialize(
      url: SupabaseEnv.projectUrl,
      anonKey: SupabaseEnv.anonKey,
    );
  }

  await AuthGate.instance.initialize();
  await AppConnectivityNotifier.instance.start();

  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  runApp(const MyApp());
  if (SupabaseEnv.isConfigured) {
    unawaited(ParamedicoOfflineRuntime.instance.start());
    unawaited(MedicoOfflineRuntime.instance.start());
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // El tema de rol sigue a la sesión: azul para médico, pizarra para admin,
    // rojo para el resto
    return ListenableBuilder(
      listenable: AuthGate.instance,
      builder: (context, _) => _buildApp(switch (AuthGate.instance.role) {
        AppUserRole.medico => TriageRoleTheme.hospital,
        AppUserRole.admin => TriageRoleTheme.admin,
        _ => TriageRoleTheme.paramedic,
      }),
    );
  }

  Widget _buildApp(TriageRoleTheme roleTheme) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'Sistema Triage',
      theme: appTheme.copyWith(extensions: [roleTheme]),
      routerConfig: appRouter,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: mq.textScaler.clamp(
              minScaleFactor: 0.9,
              maxScaleFactor: 1.15,
            ),
          ),
          child: Stack(
            children: [
              child ?? const SizedBox.shrink(),
              const Positioned.fill(child: OfflineConnectionBanner()),
            ],
          ),
        );
      },
    );
  }
}
