import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/core_providers.dart';
import '../account/controllers/account_controller.dart';
import '../account/providers/account_provider.dart';

final adminRepositoryProvider = Provider<AdminRepository>(
  (ref) => AdminRepository(
    ref.watch(accountApiClientProvider),
    ref.read(accountControllerProvider),
  ),
);

class AdminRepository {
  AdminRepository(this.api, this.account);
  final ApiClient api;
  final AccountController account;

  Future<dynamic> get(String path) => account.executeAdminRequest(
    (token) => api.get<dynamic>(
      '/api/v1/admin/$path',
      headers: {'Authorization': 'Bearer $token'},
      fromJson: (json) => json,
    ),
  );

  Future<dynamic> post(String path, Map<String, dynamic> body) =>
      account.executeAdminRequest(
        (token) => api.post<dynamic>(
          '/api/v1/admin/$path',
          headers: {'Authorization': 'Bearer $token'},
          body: body,
          fromJson: (json) => json,
        ),
      );
}
